unit FE_TargetFinder;

{$mode objfpc}{$H+}

{ Decides where on the form the new fields go: which container each one gets and
  which part of that container is free. All values are 96-dpi pixels. }

interface

uses
  Classes, Controls, FE_Types, FE_WizardModel;

type
  TFETargetFinder = class
  public
    { The components of ARoot that can receive fields. Names holds the component
      names, Captions the text for the user; both have the same order. }
    class procedure ListContainers(ARoot: TComponent; ANames, ACaptions: TStrings);

    { Detects the existing controls and fills AModel.Areas and the AreaIndex of
      every field. Areas that receive nothing are only there for the preview. }
    class procedure Assign(ARoot: TComponent; AModel: TFEWizardModel);

    { The component of an area or, for '', ARoot. }
    class function ContainerOf(ARoot: TComponent;
      const AArea: TFETargetArea): TWinControl;
    class function RootPPI(ARoot: TComponent): Integer;
  end;

implementation

uses
  SysUtils, Types, Math, StdCtrls, ExtCtrls, ComCtrls, Forms, LCLType,
  FE_LayoutEngine, FE_ReuseDetector;

const
  { A free area smaller than this is only used if the fields fit in it or the
    whole container is that small. }
  MIN_CONTENT_W = 240;
  MIN_CONTENT_H = 160;

type
  { TControl.Caption is protected. }
  TControlAccess = class(TControl);

class function TFETargetFinder.RootPPI(ARoot: TComponent): Integer;
begin
  Result := 96;
  if (ARoot is TCustomDesignControl) and
     (TCustomDesignControl(ARoot).PixelsPerInch > 0) then
    Result := TCustomDesignControl(ARoot).PixelsPerInch;
end;

function IsContainer(C: TComponent): Boolean;
begin
  Result := (C is TWinControl) and
    ((C is TPageControl) or
     (csAcceptsControls in TWinControl(C).ControlStyle)) and
    ((C is TCustomPanel) or (C is TScrollBox) or (C is TTabSheet) or
     (C is TPageControl) or
     ((C is TCustomGroupBox) and not (C is TCustomRadioGroup) and
      not (C is TCustomCheckGroup)));
end;

function ContainerCaption(C: TWinControl): string;
begin
  Result := '';
  if (C is TCustomGroupBox) or (C is TTabSheet) then
    Result := TControlAccess(TControl(C)).Caption;
end;

{ "PageControl1 > Clientes (TabSheet1)" }
function DisplayPath(ARoot: TComponent; C: TWinControl): string;
var
  Text: string;
begin
  if C = ARoot then Exit('Formulário');
  Text   := ContainerCaption(C);
  Result := C.Name;
  if (Text <> '') and not SameText(Text, C.Name) then
    Result := Text + ' (' + C.Name + ')';
  if (C.Parent <> nil) and (C.Parent <> ARoot) then
    Result := DisplayPath(ARoot, C.Parent) + ' > ' + Result;
end;

class procedure TFETargetFinder.ListContainers(ARoot: TComponent; ANames,
  ACaptions: TStrings);

  procedure AddFrom(AParent: TWinControl);
  var
    I: Integer;
    C: TControl;
  begin
    for I := 0 to AParent.ControlCount - 1 do
    begin
      C := AParent.Controls[I];
      { Controls inside a frame belong to the frame and cannot be changed here. }
      if (C.Owner <> ARoot) or not IsContainer(C) then Continue;
      ANames.Add(C.Name);
      ACaptions.Add(DisplayPath(ARoot, TWinControl(C)));
      AddFrom(TWinControl(C));
    end;
  end;

begin
  ANames.Clear;
  ACaptions.Clear;
  if ARoot is TWinControl then AddFrom(TWinControl(ARoot));
end;

class function TFETargetFinder.ContainerOf(ARoot: TComponent;
  const AArea: TFETargetArea): TWinControl;
var
  C: TComponent;
begin
  Result := TWinControl(ARoot);
  if AArea.Container = '' then Exit;
  C := ARoot.FindComponent(AArea.Container);
  if C is TWinControl then Result := TWinControl(C);
end;

{ A container that is filled by another one (Align = alClient) is only a frame
  for it: the fields go into the inner one. }
function Innermost(ARoot: TComponent; C: TWinControl): TWinControl;
var
  I: Integer;
  Inner: TControl;
begin
  Result := C;
  if C is TPageControl then Exit;
  for I := 0 to C.ControlCount - 1 do
  begin
    Inner := C.Controls[I];
    if (Inner.Align = alClient) and (Inner.Owner = ARoot) and IsContainer(Inner) then
      Exit(Innermost(ARoot, TWinControl(Inner)));
  end;
end;

{ The page of APages (any page control of ARoot if nil) with that caption. }
function FindSheet(ARoot: TComponent; APages: TPageControl;
  const ACaption: string): TTabSheet;
var
  I: Integer;
begin
  for I := 0 to ARoot.ComponentCount - 1 do
    if ARoot.Components[I] is TTabSheet then
    begin
      Result := TTabSheet(ARoot.Components[I]);
      if SameText(Result.Caption, ACaption) and
         ((APages = nil) or (Result.PageControl = APages)) then Exit;
    end;
  Result := nil;
end;

function FindGroupBox(ARoot: TComponent; const ACaption: string): TWinControl;
var
  I: Integer;
begin
  for I := 0 to ARoot.ComponentCount - 1 do
    if ARoot.Components[I] is TGroupBox then
    begin
      Result := TWinControl(ARoot.Components[I]);
      if SameText(ContainerCaption(Result), ACaption) then Exit;
    end;
  Result := nil;
end;

{ The container with most of the existing fields of the dataset, or nil. }
function ContainerOfSiblings(ARoot: TComponent;
  const AQConf: TFEQueryConfig): TWinControl;
var
  FI, I, Best: Integer;
  C: TComponent;
  P: TWinControl;
  Found: TFPList;
  Counts: array of Integer;
begin
  Result := nil;
  Best   := 0;
  Counts := nil;
  Found  := TFPList.Create;
  try
    for FI := 0 to High(AQConf.Fields) do
    begin
      if AQConf.Fields[FI].ExistingComponentName = '' then Continue;
      C := ARoot.FindComponent(AQConf.Fields[FI].ExistingComponentName);
      if not (C is TControl) then Continue;
      P := TControl(C).Parent;
      { A group box holds a chosen few of the fields. }
      while (P <> nil) and (P <> ARoot) and
            ((P is TCustomGroupBox) or (P.Owner <> ARoot) or not IsContainer(P)) do
        P := P.Parent;
      if P = nil then Continue;
      I := Found.IndexOf(P);
      if I < 0 then
      begin
        I := Found.Add(P);
        SetLength(Counts, Found.Count);
        Counts[I] := 0;
      end;
      Inc(Counts[I]);
      if Counts[I] > Best then
      begin
        Best   := Counts[I];
        Result := P;
      end;
    end;
  finally
    Found.Free;
  end;
end;

{ The page control around C, or nil. }
function PagesAround(ARoot: TComponent; C: TWinControl): TPageControl;
begin
  while (C <> nil) and (C <> ARoot) do
  begin
    if (C is TTabSheet) and (C.Owner = ARoot) then
      Exit(TTabSheet(C).PageControl);
    C := C.Parent;
  end;
  Result := nil;
end;

{ Where one field should go, before looking at the free space. }
function WantedContainer(ARoot: TComponent; AModel: TFEWizardModel;
  const AQConf: TFEQueryConfig; const AMapping: TFEFieldMapping;
  ASiblings: TWinControl): TWinControl;
var
  C: TComponent;
  Tabs: Boolean;
  Key: string;
  Sheet: TTabSheet;
begin
  Tabs := TFELayoutEngine.WantsTabs(AModel);
  Key  := TFELayoutEngine.TabKey(AModel, AQConf, AMapping);
  Result := nil;

  if AModel.TargetContainer <> '' then
  begin
    if AModel.TargetContainer = FE_TARGET_FORM then Exit(TWinControl(ARoot));
    C := ARoot.FindComponent(AModel.TargetContainer);
    if IsContainer(C) then Result := TWinControl(C);
  end;

  if Result = nil then
  begin
    if (AModel.LayoutMode = lmGroups) and (Trim(AMapping.GroupName) <> '') then
      Result := FindGroupBox(ARoot, Trim(AMapping.GroupName));
    if (Result = nil) and Tabs then
    begin
      Result := FindSheet(ARoot, nil, Key);
      { A new tab next to those the dataset already has. }
      if (Result = nil) and (ASiblings <> nil) then
        Result := PagesAround(ARoot, ASiblings);
    end;
    if Result = nil then Result := ASiblings;
    if Result = nil then Result := TWinControl(ARoot);
  end;

  Result := Innermost(ARoot, Result);
  if Result is TPageControl then
  begin
    Sheet := FindSheet(ARoot, TPageControl(Result), Key);
    if Sheet <> nil then Result := Innermost(ARoot, Sheet);
  end;
end;

procedure ClientSize(C: TWinControl; APPI: Integer; out W, H: Integer);
var
  Pages: TPageControl;
  Shown: TWinControl;
begin
  if (C is TTabSheet) and (TTabSheet(C).PageControl <> nil) then
  begin
    { A page only gets its size when it is shown for the first time. }
    Pages := TTabSheet(C).PageControl;
    Shown := Pages.ActivePage;
    if (Shown = nil) or not Shown.HandleAllocated or not Shown.IsVisible then
    begin
      W := MulDiv(Pages.Width, 96, APPI) - FE_TAB_FRAME_W;
      H := MulDiv(Pages.Height, 96, APPI) - FE_TAB_HEADER_H;
      Exit;
    end;
    C := Shown;
  end;
  W := MulDiv(C.ClientWidth, 96, APPI);
  H := MulDiv(C.ClientHeight, 96, APPI);
end;

{ Finds the free part of C. ANeeded is the height the fields take. }
procedure Measure(ARoot: TComponent; C: TWinControl; ANeeded: Integer;
  var AArea: TFETargetArea);
var
  I, N, PPI, Below: Integer;
  Child: TControl;
  Region, Free, R: TRect;
  Obstacles: array of TRect;
  Covered, AtBottom: Boolean;
begin
  PPI := TFETargetFinder.RootPPI(ARoot);
  ClientSize(C, PPI, AArea.ClientWidth, AArea.ClientHeight);
  AArea.HasRoom := True;

  if AArea.IsPageControl then
  begin
    { New pages do not compete with anything. }
    AArea.Left   := 0;
    AArea.Top    := 0;
    AArea.Width  := MulDiv(C.Width, 96, PPI);
    AArea.Height := MulDiv(C.Height, 96, PPI);
    Exit;
  end;

  Region   := Rect(0, 0, AArea.ClientWidth, AArea.ClientHeight);
  Covered  := False;
  AtBottom := False;
  Below    := 0;
  N        := 0;
  Obstacles := nil;
  SetLength(Obstacles, C.ControlCount);
  for I := 0 to C.ControlCount - 1 do
  begin
    Child := C.Controls[I];
    if Child.Owner <> ARoot then Continue;
    R := Rect(MulDiv(Child.Left, 96, PPI), MulDiv(Child.Top, 96, PPI),
      MulDiv(Child.Left + Child.Width, 96, PPI),
      MulDiv(Child.Top + Child.Height, 96, PPI));
    case Child.Align of
      alClient: Covered := True;
      alTop:    Region.Top   := Max(Region.Top, R.Bottom);
      alLeft:   Region.Left  := Max(Region.Left, R.Right);
      alRight:  Region.Right := Min(Region.Right, R.Left);
      alBottom:
        begin
          Region.Bottom := Min(Region.Bottom, R.Top);
          AtBottom := True;
        end;
    else
      { The generated fields bring a margin on the left and at the top. }
      Obstacles[N] := Rect(R.Left - FE_MARGIN, R.Top - FE_MARGIN, R.Right, R.Bottom);
      Inc(N);
      Below := Max(Below, R.Bottom);
    end;
  end;
  SetLength(Obstacles, N);

  if AArea.Scrolls then
  begin
    { There is always room at the end. }
    AArea.HasRoom := not Covered;
    if not TScrollBox(C).VertScrollBar.IsScrollBarVisible then
      Dec(Region.Right, FE_SCROLLBAR_W);
    Below := Max(Below, Region.Top);
    Free  := Rect(Region.Left, Below, Max(Region.Right, Region.Left + 40),
      Below + ANeeded);
  end
  else
  begin
    AArea.HasRoom := not Covered and TFELayoutEngine.FindFreeRect(Region,
      Obstacles, Max(Min(MIN_CONTENT_W, Region.Right - Region.Left), 1),
      Max(Min(Min(MIN_CONTENT_H, ANeeded), Region.Bottom - Region.Top), 1), Free);
    if not AArea.HasRoom and not Covered and not AtBottom and
       (Region.Right > Region.Left) then
    begin
      { Below everything else: outside the visible part, but on top of nothing. }
      AArea.HasRoom  := True;
      AArea.Overflow := True;
      Below := Max(Below, Region.Top);
      Free  := Rect(Region.Left, Below, Region.Right,
        Below + MIN_CONTENT_H);
    end;
  end;
  AArea.Left   := Free.Left;
  AArea.Top    := Free.Top;
  AArea.Width  := Free.Right - Free.Left;
  AArea.Height := Free.Bottom - Free.Top;
end;

{ What the preview shows of the controls already in C. }
procedure TakeSnapshot(ARoot: TComponent; C: TWinControl; AModel: TFEWizardModel;
  var AArea: TFETargetArea);
var
  PPI: Integer;

  function StateOf(const AName: string): TFEExistingState;
  var
    QI, FI: Integer;
  begin
    Result := esOther;
    if AName = '' then Exit;
    for QI := 0 to AModel.QueryCount - 1 do
      with AModel.GetQuery(QI) do
        for FI := 0 to High(Fields) do
          if not Fields[FI].Excluded and
             SameText(Fields[FI].ExistingComponentName, AName) then
            if Fields[FI].Rebinds then
              Exit(esRebound)
            else
              Exit(esKept);
  end;

  procedure AddFrom(AParent: TWinControl; ADX, ADY: Integer);
  var
    I, N: Integer;
    Child: TControl;
    R: TRect;
  begin
    for I := 0 to AParent.ControlCount - 1 do
    begin
      Child := AParent.Controls[I];
      if Child.Owner <> ARoot then Continue;
      if (Child is TTabSheet) and (AParent is TPageControl) and
         (TPageControl(AParent).ActivePage <> Child) then Continue;
      R := Rect(ADX + MulDiv(Child.Left, 96, PPI), ADY + MulDiv(Child.Top, 96, PPI),
        ADX + MulDiv(Child.Left + Child.Width, 96, PPI),
        ADY + MulDiv(Child.Top + Child.Height, 96, PPI));
      N := Length(AArea.Existing);
      SetLength(AArea.Existing, N + 1);
      AArea.Existing[N].Bounds      := R;
      AArea.Existing[N].IsContainer := IsContainer(Child);
      AArea.Existing[N].IsLabel     := Child is TCustomLabel;
      AArea.Existing[N].State       := StateOf(Child.Name);
      if AArea.Existing[N].IsLabel then
        AArea.Existing[N].Text := TControlAccess(Child).Caption
      else
        AArea.Existing[N].Text := Child.Name;
      if AArea.Existing[N].IsContainer then
      begin
        { The caption of a group box and the tabs are above the content. }
        if Child is TCustomGroupBox then
          Inc(R.Top, FE_GROUP_HEAD_H - 4)
        { The LCL places every page at 0,0. }
        else if Child is TPageControl then
        begin
          Inc(R.Left, FE_TAB_FRAME_W div 2);
          Inc(R.Top, FE_TAB_HEADER_H - FE_TAB_FRAME_W div 2);
        end;
        AddFrom(TWinControl(Child), R.Left, R.Top);
      end;
    end;
  end;

begin
  PPI := TFETargetFinder.RootPPI(ARoot);
  AArea.Existing := nil;
  if AArea.IsPageControl then Exit;
  AddFrom(C, 0, 0);
end;

class procedure TFETargetFinder.Assign(ARoot: TComponent; AModel: TFEWizardModel);
var
  Targets: TFPList;     // container of every area
  Wanted: array of array of TWinControl;
  Moved: Boolean;

  procedure FillArea(var AArea: TFETargetArea; C: TWinControl);
  begin
    AArea := Default(TFETargetArea);
    if C <> ARoot then AArea.Container := C.Name;
    AArea.Path          := DisplayPath(ARoot, C);
    AArea.Caption       := ContainerCaption(C);
    AArea.IsPageControl := C is TPageControl;
    AArea.Scrolls       := (C is TScrollBox) and (C <> ARoot);
    { Inside a page the tabs are already there. }
    AArea.NoTabs        := PagesAround(ARoot, C) <> nil;
  end;

  procedure BuildAreas;
  var
    QI, FI, I: Integer;
    QConf: TFEQueryConfig;
    Area: TFETargetArea;
  begin
    Targets.Clear;
    AModel.Areas := nil;
    for QI := 0 to AModel.QueryCount - 1 do
    begin
      QConf := AModel.GetQuery(QI);
      for FI := 0 to High(QConf.Fields) do
      begin
        QConf.Fields[FI].AreaIndex := -1;
        if Wanted[QI][FI] = nil then Continue;
        I := Targets.IndexOf(Wanted[QI][FI]);
        if I < 0 then I := Targets.Add(Wanted[QI][FI]);
        QConf.Fields[FI].AreaIndex := I;
      end;
      AModel.SetQuery(QI, QConf);
    end;
    SetLength(AModel.Areas, Targets.Count);
    for I := 0 to Targets.Count - 1 do
    begin
      FillArea(Area, TWinControl(Targets[I]));
      Area.HasFields := True;
      ClientSize(TWinControl(Targets[I]), RootPPI(ARoot), Area.Width, Area.Height);
      AModel.Areas[I] := Area;
      Measure(ARoot, TWinControl(Targets[I]),
        TFELayoutEngine.NeededHeight(AModel, I), AModel.Areas[I]);
    end;
  end;

var
  QI, FI, I: Integer;
  QConf: TFEQueryConfig;
  Siblings, C: TWinControl;
begin
  AModel.Areas := nil;
  if not (ARoot is TWinControl) then Exit;
  TFEReuseDetector.Detect(ARoot, AModel);
  TFELayoutEngine.SetFont(TControlAccess(TControl(ARoot)).Font, RootPPI(ARoot));

  Wanted := nil;
  SetLength(Wanted, AModel.QueryCount);
  for QI := 0 to AModel.QueryCount - 1 do
  begin
    QConf    := AModel.GetQuery(QI);
    Siblings := ContainerOfSiblings(ARoot, QConf);
    SetLength(Wanted[QI], Length(QConf.Fields));
    for FI := 0 to High(QConf.Fields) do
      if QConf.Fields[FI].Excluded or
         (QConf.Fields[FI].ExistingComponentName <> '') then
        Wanted[QI][FI] := nil
      else
        Wanted[QI][FI] := WantedContainer(ARoot, AModel, QConf,
          QConf.Fields[FI], Siblings);
  end;

  Targets := TFPList.Create;
  try
    BuildAreas;
    { The automatic choice leaves a panel or group box that is full. A page or
      the form stays: outside of it the fields would be out of place. }
    if AModel.TargetContainer = '' then
      repeat
        Moved := False;
        for I := 0 to High(AModel.Areas) do
        begin
          C := TWinControl(Targets[I]);
          if (AModel.Areas[I].HasRoom and not AModel.Areas[I].Overflow) or
             (C = ARoot) or (C is TTabSheet) or (C is TPageControl) then Continue;
          repeat
            C := C.Parent;
          until (C = nil) or (C = ARoot) or ((C.Owner = ARoot) and IsContainer(C));
          if C = nil then Continue;
          for QI := 0 to High(Wanted) do
            for FI := 0 to High(Wanted[QI]) do
              if Wanted[QI][FI] = TWinControl(Targets[I]) then
                Wanted[QI][FI] := C;
          Moved := True;
        end;
        if Moved then BuildAreas;
      until not Moved;

    { The preview also shows the form itself, unless one of the containers
      fills it. }
    if (Targets.IndexOf(ARoot) < 0) and
       (Targets.IndexOf(Innermost(ARoot, TWinControl(ARoot))) < 0) then
    begin
      I := Length(AModel.Areas);
      SetLength(AModel.Areas, I + 1);
      FillArea(AModel.Areas[I], TWinControl(ARoot));
      Targets.Add(ARoot);
      Measure(ARoot, TWinControl(ARoot), MIN_CONTENT_H, AModel.Areas[I]);
    end;
    for I := 0 to High(AModel.Areas) do
      TakeSnapshot(ARoot, TWinControl(Targets[I]), AModel, AModel.Areas[I]);
  finally
    Targets.Free;
  end;
  AModel.SelectArea(0);
end;

end.
