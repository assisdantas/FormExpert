unit FE_LayoutEngine;

{$mode objfpc}{$H+}

{ Single source of truth for where everything goes. Both the preview and the
  component generator consume the same TFELayoutPlan, so what the user sees in
  Step 6 is what is created. All values are 96-dpi pixels. }

interface

uses
  Types, Graphics, FE_Types, FE_WizardModel;

type
  { One field. Rects are relative to the client area of the owning group. }
  TFELayoutItem = record
    QueryIndex: Integer;
    FieldIndex: Integer;
    HasLabel:   Boolean;
    LabelRect:  TRect;
    CtrlRect:   TRect;
  end;

  { Caption = '' means the items sit directly on the page (no TGroupBox).
    Bounds is relative to the page and includes the group box frame. }
  TFELayoutGroup = record
    Caption: string;
    Bounds:  TRect;
    Items:   array of TFELayoutItem;
  end;

  TFELayoutPage = record
    Caption:       string;
    Groups:        array of TFELayoutGroup;
    ContentHeight: Integer;
    UseScrollBox:  Boolean;
  end;

  TFELayoutPlan = record
    UseTabs: Boolean;
    Pages:   array of TFELayoutPage;
  end;

  TFELayoutEngine = class
  private
    class procedure LayoutGroup(AModel: TFEWizardModel;
      var AGroup: TFELayoutGroup; ATop, AWidth: Integer);
  public
    class procedure ComputeColumns(var AMappings: TFEFieldMappings;
      AColumnCount: Integer);

    { Check boxes and radio groups show their own caption. }
    class function HasOwnCaption(const AClassName: string): Boolean;
    class function ControlHeight(const AMapping: TFEFieldMapping): Integer;
    { Not wider than AColumn. }
    class function ControlWidth(const AMapping: TFEFieldMapping;
      AProportional: Boolean; AColumn: Integer): Integer;

    { The font of the form, for the two functions below. }
    class procedure SetFont(AFont: TFont; APPI: Integer);
    class function TextWidth(const AText: string): Integer;
    { Height of a label that breaks AText between words at AWidth. }
    class function LabelHeight(const AText: string; AWidth: Integer): Integer;

    { The largest rectangle of ARegion that is clear of AObstacles and at least
      AMinWidth x AMinHeight. }
    class function FindFreeRect(const ARegion: TRect;
      const AObstacles: array of TRect; AMinWidth, AMinHeight: Integer;
      out AFree: TRect): Boolean;

    { Whether the options ask for tabs, and on which one a field goes. }
    class function WantsTabs(AModel: TFEWizardModel): Boolean;
    class function TabKey(AModel: TFEWizardModel; const AQConf: TFEQueryConfig;
      const AMapping: TFEFieldMapping): string;
    { Height the fields of an area take, without scrolling. Selects the area. }
    class function NeededHeight(AModel: TFEWizardModel; AArea: Integer): Integer;

    { Plans the fields of the selected area. Excluded fields and those with
      ExistingComponentName <> '' (already on the form) are left out. }
    class function BuildPlan(AModel: TFEWizardModel): TFELayoutPlan;
  end;

const
  { Space taken by the TPageControl header/frame, a TGroupBox frame and the
    vertical scroll bar. }
  FE_TAB_HEADER_H = 28;
  FE_TAB_FRAME_W  = 10;
  FE_GROUP_HEAD_H = 20;
  FE_GROUP_FRAME  = 4;
  FE_SCROLLBAR_W  = 20;

implementation

uses
  SysUtils, StrUtils, Math, LCLType;

var
  Meter: TBitmap = nil;   // only its canvas is used
  MeterPPI: Integer = 96;

function MeterCanvas: TCanvas;
begin
  if Meter = nil then
  begin
    Meter := TBitmap.Create;
    Meter.SetSize(1, 1);
  end;
  Result := Meter.Canvas;
end;

class procedure TFELayoutEngine.SetFont(AFont: TFont; APPI: Integer);
begin
  MeterCanvas.Font.Assign(AFont);
  MeterPPI := APPI;
end;

class function TFELayoutEngine.TextWidth(const AText: string): Integer;
begin
  Result := MulDiv(MeterCanvas.TextWidth(AText), 96, MeterPPI);
end;

class function TFELayoutEngine.LabelHeight(const AText: string;
  AWidth: Integer): Integer;
var
  Lines, P: Integer;
  Rest, Line, Word: string;
begin
  Lines := 1;
  Line  := '';
  Rest  := Trim(AText);
  while Rest <> '' do
  begin
    P := Pos(' ', Rest);
    if P = 0 then P := Length(Rest) + 1;
    Word := Copy(Rest, 1, P - 1);
    Rest := TrimLeft(Copy(Rest, P, MaxInt));
    if (Line <> '') and (TextWidth(Line + ' ' + Word) > AWidth) then
    begin
      Inc(Lines);
      Line := Word;
    end
    else
      Line := Line + IfThen(Line <> '', ' ', '') + Word;
  end;
  if Lines = 1 then
    Result := FE_LABEL_H
  else
    Result := Max(FE_LABEL_H,
      Lines * MulDiv(MeterCanvas.TextHeight('Ág'), 96, MeterPPI) + 2);
end;

class function TFELayoutEngine.ControlWidth(const AMapping: TFEFieldMapping;
  AProportional: Boolean; AColumn: Integer): Integer;
const
  BORDER = 16;   // frame and inner margin of an edit

  { For that many digits or characters; '0' is as wide as a common letter. }
  function Chars(ACount: Integer): Integer;
  begin
    Result := ACount * TextWidth('0000000000') div 10 + BORDER;
  end;

var
  Size: Integer;
begin
  Result := AMapping.Width;
  { The caption is part of the control. }
  if HasOwnCaption(AMapping.ComponentClass) then Exit(AColumn);
  if Result <= 0 then Result := FE_CTRL_W;
  { FE_CTRL_W is the untouched default, as in ControlHeight. }
  if AProportional and (Result = FE_CTRL_W) then
  begin
    Result := AColumn;
    if not AnsiMatchText(AMapping.ComponentClass, ['TMemo', 'TDBMemo', 'TImage',
         'TDBImage', 'TDBLookupComboBox']) then
      case AMapping.FieldKind of
        fkString:
          begin
            Size := AMapping.ValidationRule.MaxLength;
            if Size = 0 then Size := AMapping.Source.MaxLength;
            if (Size > 0) and (Size < 1000) then
              Result := Max(Chars(Size), 60);
          end;
        fkInteger, fkAutoInc: Result := Chars(11);
        fkLargeInt:           Result := Chars(20);
        fkFloat:              Result := Chars(15);
        fkDate:               Result := Chars(10);
        fkTime:               Result := Chars(8);
        fkDateTime:           Result := Chars(19);
      end;
    { The button of these classes. }
    if AnsiMatchText(AMapping.ComponentClass, ['TComboBox', 'TDBComboBox',
         'TSpinEdit', 'TFloatSpinEdit', 'TDateTimePicker', 'TDBDateTimePicker']) then
      Inc(Result, 20);
  end;
  Result := Min(Result, AColumn);
end;

class procedure TFELayoutEngine.ComputeColumns(var AMappings: TFEFieldMappings;
  AColumnCount: Integer);
var
  I: Integer;
begin
  if AColumnCount < 1 then AColumnCount := 1;
  for I := 0 to High(AMappings) do
    AMappings[I].ColumnIndex := I mod AColumnCount;
end;

class function TFELayoutEngine.HasOwnCaption(const AClassName: string): Boolean;
begin
  Result := AnsiMatchText(AClassName,
    ['TCheckBox', 'TDBCheckBox', 'TRadioGroup', 'TDBRadioGroup']);
end;

class function TFELayoutEngine.ControlHeight(
  const AMapping: TFEFieldMapping): Integer;
begin
  Result := AMapping.Height;
  { FE_CTRL_H is the untouched default: pick one that suits the class. }
  if (Result > 0) and (Result <> FE_CTRL_H) then Exit;
  if AnsiMatchText(AMapping.ComponentClass, ['TMemo', 'TDBMemo']) then
    Result := 70
  else if AnsiMatchText(AMapping.ComponentClass, ['TImage', 'TDBImage']) then
    Result := 100
  else if AnsiMatchText(AMapping.ComponentClass, ['TRadioGroup', 'TDBRadioGroup']) then
    Result := 64
  else
    Result := FE_CTRL_H;
end;

class procedure TFELayoutEngine.LayoutGroup(AModel: TFEWizardModel;
  var AGroup: TFELayoutGroup; ATop, AWidth: Integer);
var
  Cols, ColW, InnerW, I, J, Col, X, Y, W, H, RowH, LabelH, OwnH: Integer;

  function Field(AItem: Integer): TFEFieldMapping;
  begin
    Result := AModel.GetQuery(AGroup.Items[AItem].QueryIndex)
      .Fields[AGroup.Items[AItem].FieldIndex];
  end;

begin
  Cols   := Max(AModel.ColumnCount, 1);
  InnerW := AWidth;
  if AGroup.Caption <> '' then
    Dec(InnerW, 2 * (FE_MARGIN + FE_GROUP_FRAME));
  ColW := Max((InnerW - FE_MARGIN * (Cols + 1)) div Cols, 40);

  Y      := FE_MARGIN;
  RowH   := 0;
  LabelH := FE_LABEL_H;
  for I := 0 to High(AGroup.Items) do
  begin
    Col := I mod Cols;
    if Col = 0 then
    begin
      if I > 0 then Inc(Y, RowH + FE_ROW_GAP);
      RowH := 0;
      { One height for the whole row, so that the controls line up. It is there
        even without a label, for a check box next to an edit. }
      LabelH := FE_LABEL_H;
      for J := I to Min(I + Cols - 1, High(AGroup.Items)) do
        if AGroup.Items[J].HasLabel then
          LabelH := Max(LabelH, LabelHeight(Field(J).LabelCaption, ColW));
    end;
    X := FE_MARGIN + Col * (ColW + FE_MARGIN);
    W := ControlWidth(Field(I), AModel.ProportionalWidth, ColW);
    H := ControlHeight(Field(I));
    OwnH := LabelHeight(Field(I).LabelCaption, ColW);

    { The label may be wider than its control, but not than the column. }
    AGroup.Items[I].LabelRect := Bounds(X, Y + Max(LabelH - OwnH, 0), ColW,
      Min(OwnH, LabelH));
    AGroup.Items[I].CtrlRect  := Bounds(X, Y + LabelH + 2, W, H);
    RowH := Max(RowH, LabelH + 2 + H);
  end;
  Inc(Y, RowH + FE_MARGIN);

  if AGroup.Caption <> '' then
    AGroup.Bounds := Bounds(FE_MARGIN, ATop + FE_MARGIN,
      AWidth - 2 * FE_MARGIN, Y + FE_GROUP_HEAD_H + FE_GROUP_FRAME)
  else
    AGroup.Bounds := Bounds(0, ATop, AWidth, Y);
end;

class function TFELayoutEngine.FindFreeRect(const ARegion: TRect;
  const AObstacles: array of TRect; AMinWidth, AMinHeight: Integer;
  out AFree: TRect): Boolean;
var
  L, R, T, I, Y, Bottom: Integer;
  X1, X2: Integer;
  Best, Area: Int64;
begin
  AFree := Rect(0, 0, 0, 0);
  Best  := 0;
  { The largest free rectangle touches an obstacle or the border on every side.
    Index -1 stands for the border. }
  for L := -1 to High(AObstacles) do
  begin
    X1 := ARegion.Left;
    if L >= 0 then X1 := Max(X1, AObstacles[L].Right);
    for R := -1 to High(AObstacles) do
    begin
      X2 := ARegion.Right;
      if R >= 0 then X2 := Min(X2, AObstacles[R].Left);
      if X2 - X1 < AMinWidth then Continue;
      for T := -1 to High(AObstacles) do
      begin
        Y := ARegion.Top;
        if T >= 0 then Y := Max(Y, AObstacles[T].Bottom);
        Area := Int64(X2 - X1) * (ARegion.Bottom - Y);
        if (ARegion.Bottom - Y < AMinHeight) or (Area <= Best) then Continue;
        { Down to the first obstacle below Y; none may lie across Y. }
        Bottom := ARegion.Bottom;
        for I := 0 to High(AObstacles) do
          if (AObstacles[I].Left < X2) and (AObstacles[I].Right > X1) and
             (AObstacles[I].Bottom > Y) then
            Bottom := Min(Bottom, AObstacles[I].Top);
        Area := Int64(X2 - X1) * (Bottom - Y);
        if (Bottom - Y >= AMinHeight) and (Area > Best) then
        begin
          Best  := Area;
          AFree := Rect(X1, Y, X2, Bottom);
        end;
      end;
    end;
  end;
  Result := Best > 0;
end;

class function TFELayoutEngine.WantsTabs(AModel: TFEWizardModel): Boolean;
begin
  Result := (AModel.LayoutMode = lmTabs) or
    (AModel.UsePageControl and (AModel.QueryCount > 1));
end;

class function TFELayoutEngine.TabKey(AModel: TFEWizardModel;
  const AQConf: TFEQueryConfig; const AMapping: TFEFieldMapping): string;
begin
  if (AModel.LayoutMode = lmTabs) and (Trim(AMapping.TabName) <> '') then
    Result := Trim(AMapping.TabName)
  else
    Result := IfThen(AQConf.TabCaption <> '', AQConf.TabCaption,
      AQConf.QueryComponentName);
end;

class function TFELayoutEngine.NeededHeight(AModel: TFEWizardModel;
  AArea: Integer): Integer;
var
  Plan: TFELayoutPlan;
  I: Integer;
  Scroll: Boolean;
begin
  AModel.SelectArea(AArea);
  Scroll := AModel.UseScrollBox;
  AModel.UseScrollBox := False;
  try
    Plan := BuildPlan(AModel);
  finally
    AModel.UseScrollBox := Scroll;
  end;
  Result := 0;
  for I := 0 to High(Plan.Pages) do
    Result := Max(Result, Plan.Pages[I].ContentHeight);
  if Plan.UseTabs then
    Inc(Result, FE_TAB_HEADER_H + 2 * FE_MARGIN);
end;

class function TFELayoutEngine.BuildPlan(AModel: TFEWizardModel): TFELayoutPlan;
var
  QI, FI, PI, GI, N, Top, PageW, PageH: Integer;
  QConf: TFEQueryConfig;
  FM: TFEFieldMapping;
  PageKey, GroupKey: string;
  Area: TFETargetArea;

  function FindPage(const ACaption: string): Integer;
  begin
    Result := High(BuildPlan.Pages);
    while (Result >= 0) and not SameText(BuildPlan.Pages[Result].Caption, ACaption) do
      Dec(Result);
    if Result >= 0 then Exit;
    Result := Length(BuildPlan.Pages);
    SetLength(BuildPlan.Pages, Result + 1);
    BuildPlan.Pages[Result].Caption       := ACaption;
    BuildPlan.Pages[Result].Groups        := nil;
    BuildPlan.Pages[Result].ContentHeight := 0;
    BuildPlan.Pages[Result].UseScrollBox  := False;
  end;

  function FindGroup(APage: Integer; const ACaption: string): Integer;
  begin
    Result := High(BuildPlan.Pages[APage].Groups);
    while (Result >= 0) and
          not SameText(BuildPlan.Pages[APage].Groups[Result].Caption, ACaption) do
      Dec(Result);
    if Result >= 0 then Exit;
    Result := Length(BuildPlan.Pages[APage].Groups);
    SetLength(BuildPlan.Pages[APage].Groups, Result + 1);
    BuildPlan.Pages[APage].Groups[Result].Caption := ACaption;
    BuildPlan.Pages[APage].Groups[Result].Items   := nil;
  end;

begin
  Result.Pages   := nil;
  Area := Default(TFETargetArea);
  if AModel.CurrentArea <= High(AModel.Areas) then
    Area := AModel.Areas[AModel.CurrentArea];
  Result.UseTabs := Area.IsPageControl or (WantsTabs(AModel) and not Area.NoTabs);

  for QI := 0 to AModel.QueryCount - 1 do
  begin
    QConf := AModel.GetQuery(QI);
    for FI := 0 to High(QConf.Fields) do
    begin
      FM := QConf.Fields[FI];
      if FM.Excluded or (FM.ExistingComponentName <> '') or
         (FM.AreaIndex <> AModel.CurrentArea) then Continue;

      PageKey := '';
      if Result.UseTabs then
        PageKey := TabKey(AModel, QConf, FM);
      GroupKey := '';
      if AModel.LayoutMode = lmGroups then
        GroupKey := Trim(FM.GroupName);
      { Already inside the group box of that name. }
      if SameText(GroupKey, Area.Caption) then
        GroupKey := '';

      PI := FindPage(PageKey);
      GI := FindGroup(PI, GroupKey);
      N  := Length(Result.Pages[PI].Groups[GI].Items);
      SetLength(Result.Pages[PI].Groups[GI].Items, N + 1);
      Result.Pages[PI].Groups[GI].Items[N].QueryIndex := QI;
      Result.Pages[PI].Groups[GI].Items[N].FieldIndex := FI;
      Result.Pages[PI].Groups[GI].Items[N].HasLabel   :=
        not HasOwnCaption(FM.ComponentClass);
    end;
  end;

  PageW := AModel.TargetWidth;
  PageH := AModel.TargetHeight;
  if Result.UseTabs then
  begin
    Dec(PageW, FE_TAB_FRAME_W);
    Dec(PageH, FE_TAB_HEADER_H);
    if not Area.IsPageControl then
    begin
      Dec(PageW, 2 * FE_MARGIN);
      Dec(PageH, 2 * FE_MARGIN);
    end;
  end;

  for PI := 0 to High(Result.Pages) do
  begin
    Top := 0;
    for GI := 0 to High(Result.Pages[PI].Groups) do
    begin
      LayoutGroup(AModel, Result.Pages[PI].Groups[GI], Top, PageW);
      Top := Result.Pages[PI].Groups[GI].Bounds.Bottom;
    end;

    if AModel.UseScrollBox and not Area.Scrolls and (Top > PageH) then
    begin
      { Lay out again, leaving room for the scroll bar. }
      Result.Pages[PI].UseScrollBox := True;
      Top := 0;
      for GI := 0 to High(Result.Pages[PI].Groups) do
      begin
        LayoutGroup(AModel, Result.Pages[PI].Groups[GI], Top,
          PageW - FE_SCROLLBAR_W);
        Top := Result.Pages[PI].Groups[GI].Bounds.Bottom;
      end;
    end;
    Result.Pages[PI].ContentHeight := Top;
  end;
end;

finalization
  Meter.Free;

end.
