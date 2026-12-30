unit FE_PreviewRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, Graphics, Controls, ExtCtrls,
  FE_Types, FE_WizardModel, FE_LayoutEngine;

type
  { Paints a mock of the result onto a TPaintBox, from the same areas and plans
    the generator uses: first every container with what it already has and the
    new fields in their place, then the content of new tabs and scroll boxes.
    Call Render whenever the model changes. }
  TFEPreviewRenderer = class
  private
    FPaintBox: TPaintBox;
    FModel:    TFEWizardModel;
    FPlans:    array of TFELayoutPlan;   // one per area
    FWidth:    Integer;
    FCanvas:   TCanvas;                  // nil while only measuring

    procedure PaintHandler(Sender: TObject);
    procedure DrawTitle(const AText: string; var AY: Integer);
    procedure DrawBox(const R: TRect; AFill, ALine, AFont: TColor;
      const AText: string);
    procedure DrawItem(const AItem: TFELayoutItem; ADX, ADY: Integer);
    procedure DrawExisting(const ABox: TFEExistingBox; ADX, ADY: Integer);
    procedure DrawPage(const APage: TFELayoutPage; AX, AY: Integer);
    procedure DrawArea(AIndex: Integer; var AY: Integer);
    { Draws, or with FCanvas = nil only measures. Returns the height. }
    function  DrawAll: Integer;
  public
    constructor Create(APaintBox: TPaintBox; AModel: TFEWizardModel);
    procedure Render;
    procedure DrawTo(ACanvas: TCanvas; AWidth, AHeight: Integer);
  end;

implementation

uses
  SysUtils, Types, Math;

const
  TITLE_H     = 22;
  SECTION_GAP = 14;

  CL_BACK     = TColor($00F0F0F0);
  CL_FORM     = TColor($00FAFAFA);
  CL_EXISTING = TColor($00E2E2E2);
  CL_KEPT     = TColor($00DCF0DC);
  CL_REBOUND  = TColor($00BFE4FF);
  CL_NEW_LINE = TColor($00C06000);

constructor TFEPreviewRenderer.Create(APaintBox: TPaintBox;
  AModel: TFEWizardModel);
begin
  inherited Create;
  FPaintBox := APaintBox;
  FModel    := AModel;
  FPaintBox.OnPaint := @PaintHandler;
end;

procedure TFEPreviewRenderer.Render;
var
  I, H: Integer;
begin
  FPlans := nil;
  SetLength(FPlans, Length(FModel.Areas));
  FWidth := 0;
  for I := 0 to High(FModel.Areas) do
  begin
    FModel.SelectArea(I);
    FPlans[I] := TFELayoutEngine.BuildPlan(FModel);
    FWidth := Max(FWidth, Max(FModel.Areas[I].ClientWidth, FModel.Areas[I].Width));
  end;
  FCanvas := nil;
  H := DrawAll;
  { The scroll box around the paint box follows its size. }
  FPaintBox.SetBounds(FPaintBox.Left, FPaintBox.Top, FWidth + 2 * FE_MARGIN,
    Max(H, 60));
  FPaintBox.Invalidate;
end;

procedure TFEPreviewRenderer.PaintHandler(Sender: TObject);
begin
  DrawTo(FPaintBox.Canvas, FPaintBox.Width, FPaintBox.Height);
end;

procedure TFEPreviewRenderer.DrawTo(ACanvas: TCanvas; AWidth, AHeight: Integer);
begin
  FCanvas := ACanvas;
  try
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := CL_BACK;
    ACanvas.FillRect(Rect(0, 0, AWidth, AHeight));
    DrawAll;
  finally
    FCanvas := nil;
  end;
end;

procedure TFEPreviewRenderer.DrawTitle(const AText: string; var AY: Integer);
begin
  if FCanvas <> nil then
  begin
    FCanvas.Brush.Style := bsClear;
    FCanvas.Font.Style  := [fsBold];
    FCanvas.Font.Size   := 9;
    FCanvas.Font.Color  := clBlack;
    FCanvas.TextOut(FE_MARGIN, AY + 2, AText);
    FCanvas.Font.Style  := [];
  end;
  Inc(AY, TITLE_H);
end;

procedure TFEPreviewRenderer.DrawBox(const R: TRect; AFill, ALine, AFont: TColor;
  const AText: string);
begin
  if FCanvas = nil then Exit;
  FCanvas.Brush.Style := bsSolid;
  FCanvas.Brush.Color := AFill;
  FCanvas.Pen.Color   := ALine;
  FCanvas.Rectangle(R);
  FCanvas.Brush.Style := bsClear;
  FCanvas.Font.Size   := 8;
  FCanvas.Font.Color  := AFont;
  FCanvas.TextRect(R, R.Left + 3, R.Top + 3, AText);
end;

procedure TFEPreviewRenderer.DrawItem(const AItem: TFELayoutItem;
  ADX, ADY: Integer);
var
  FM: TFEFieldMapping;
  R: TRect;
  Style: TTextStyle;
begin
  if FCanvas = nil then Exit;
  FM := FModel.GetQuery(AItem.QueryIndex).Fields[AItem.FieldIndex];
  if AItem.HasLabel then
  begin
    R := AItem.LabelRect;
    Types.OffsetRect(R, ADX, ADY);
    FCanvas.Brush.Style := bsClear;
    FCanvas.Font.Size   := 8;
    FCanvas.Font.Color  := clBlack;
    { Breaks lines like the label that is generated. }
    Style := FCanvas.TextStyle;
    Style.SingleLine := False;
    Style.Wordbreak  := True;
    FCanvas.TextRect(R, R.Left, R.Top + 2, FM.LabelCaption, Style);
  end;
  R := AItem.CtrlRect;
  Types.OffsetRect(R, ADX, ADY);
  if AItem.HasLabel then
    DrawBox(R, clWhite, CL_NEW_LINE, CL_NEW_LINE, FM.ComponentClass)
  else
    DrawBox(R, clWhite, CL_NEW_LINE, clBlack,
      FM.LabelCaption + ' (' + FM.ComponentClass + ')');
end;

procedure TFEPreviewRenderer.DrawExisting(const ABox: TFEExistingBox;
  ADX, ADY: Integer);
const
  Fills: array[TFEExistingState] of TColor = (CL_EXISTING, CL_KEPT, CL_REBOUND);
var
  R: TRect;
begin
  if FCanvas = nil then Exit;
  R := ABox.Bounds;
  Types.OffsetRect(R, ADX, ADY);
  if ABox.IsLabel then
  begin
    FCanvas.Brush.Style := bsClear;
    FCanvas.Font.Size   := 8;
    FCanvas.Font.Color  := clGray;
    FCanvas.TextRect(R, R.Left, R.Top, ABox.Text);
  end
  else if ABox.IsContainer then
    DrawBox(R, CL_FORM, clSilver, clSilver, ABox.Text)
  else
    DrawBox(R, Fills[ABox.State], clSilver, clGray, ABox.Text);
end;

procedure TFEPreviewRenderer.DrawPage(const APage: TFELayoutPage; AX, AY: Integer);
var
  GI, II: Integer;
  R: TRect;
begin
  if FCanvas = nil then Exit;
  for GI := 0 to High(APage.Groups) do
    with APage.Groups[GI] do
    begin
      R := Bounds;
      Types.OffsetRect(R, AX, AY);
      if Caption <> '' then
      begin
        FCanvas.Brush.Style := bsClear;
        FCanvas.Pen.Color   := CL_NEW_LINE;
        FCanvas.Rectangle(R.Left, R.Top + 8, R.Right, R.Bottom);
        FCanvas.Brush.Style := bsSolid;
        FCanvas.Brush.Color := CL_FORM;
        FCanvas.Font.Size   := 8;
        FCanvas.Font.Color  := clBlack;
        FCanvas.TextOut(R.Left + 8, R.Top, ' ' + Caption + ' ');
        Inc(R.Left, FE_GROUP_FRAME);
        Inc(R.Top, FE_GROUP_HEAD_H);
      end;
      for II := 0 to High(Items) do
        DrawItem(Items[II], R.Left, R.Top);
    end;
end;

procedure TFEPreviewRenderer.DrawArea(AIndex: Integer; var AY: Integer);
var
  Area: TFETargetArea;
  Plan: TFELayoutPlan;
  I, H, Bottom, X: Integer;
  HasPages, Inline_: Boolean;
  R: TRect;
begin
  Area     := FModel.Areas[AIndex];
  Plan     := FPlans[AIndex];
  X        := FE_MARGIN;
  HasPages := Length(Plan.Pages) > 0;
  { In place, unless the fields go into something new with a content of its own. }
  Inline_  := HasPages and not Plan.UseTabs and not Plan.Pages[0].UseScrollBox;

  if not Area.IsPageControl then
  begin
    DrawTitle(Area.Path, AY);
    H := Area.ClientHeight;
    if Area.Scrolls then
      for I := 0 to High(Area.Existing) do
        H := Max(H, Area.Existing[I].Bounds.Bottom + FE_MARGIN);
    { The outline ends where the container ends; what is below is not visible. }
    if Area.Scrolls and Inline_ then
      H := Max(H, Area.Top + Plan.Pages[0].ContentHeight);
    DrawBox(Rect(X, AY, X + Area.ClientWidth, AY + H), CL_FORM, clGray, clGray, '');
    Bottom := H;
    for I := 0 to High(Area.Existing) do
    begin
      DrawExisting(Area.Existing[I], X, AY);
      Bottom := Max(Bottom, Area.Existing[I].Bounds.Bottom);
    end;
    if Inline_ then
    begin
      DrawPage(Plan.Pages[0], X + Area.Left, AY + Area.Top);
      Bottom := Max(Bottom, Area.Top + Plan.Pages[0].ContentHeight);
    end
    else if HasPages then
    begin
      R := Rect(X + Area.Left, AY + Area.Top, X + Area.Left + Area.Width,
        AY + Area.Top + Area.Height);
      if Plan.UseTabs then
      begin
        Types.InflateRect(R, -FE_MARGIN, -FE_MARGIN);
        DrawBox(R, clWhite, CL_NEW_LINE, CL_NEW_LINE,
          'TPageControl novo (conteúdo abaixo)');
      end
      else
        DrawBox(R, clWhite, CL_NEW_LINE, CL_NEW_LINE,
          'TScrollBox novo (conteúdo abaixo)');
      Bottom := Max(Bottom, Area.Top + Area.Height);
    end;
    Inc(AY, Bottom + SECTION_GAP);
  end;

  if HasPages and not Inline_ then
    for I := 0 to High(Plan.Pages) do
    begin
      if Area.IsPageControl then
        DrawTitle('Aba nova em ' + Area.Path + ': ' + Plan.Pages[I].Caption, AY)
      else if Plan.UseTabs then
        DrawTitle('Aba nova: ' + Plan.Pages[I].Caption, AY)
      else
        DrawTitle('Conteúdo do TScrollBox novo', AY);
      DrawBox(Rect(X, AY, X + Area.Width, AY + Plan.Pages[I].ContentHeight),
        CL_FORM, CL_NEW_LINE, clGray, '');
      DrawPage(Plan.Pages[I], X, AY);
      Inc(AY, Plan.Pages[I].ContentHeight + SECTION_GAP);
    end;
end;

function TFEPreviewRenderer.DrawAll: Integer;
var
  I: Integer;
  AnyNew, AnyKept, AnyRebound: Boolean;

  procedure Legend(AShow: Boolean; AFill, ALine: TColor; const AText: string;
    var AX: Integer);
  begin
    if not AShow then Exit;
    DrawBox(Rect(AX, Result + 2, AX + 14, Result + 16), AFill, ALine, clBlack, '');
    if FCanvas <> nil then
    begin
      FCanvas.Font.Size  := 8;
      FCanvas.Font.Color := clBlack;
      FCanvas.TextOut(AX + 20, Result + 2, AText);
    end;
    Inc(AX, 130);
  end;

var
  QI, X: Integer;
begin
  Result     := 6;
  AnyNew     := False;
  AnyKept    := False;
  AnyRebound := False;
  for I := 0 to High(FModel.Areas) do
    AnyNew := AnyNew or FModel.Areas[I].HasFields;
  for QI := 0 to FModel.QueryCount - 1 do
    for I := 0 to High(FModel.GetQuery(QI).Fields) do
      with FModel.GetQuery(QI).Fields[I] do
        if not Excluded and (ExistingComponentName <> '') then
          if Rebinds then AnyRebound := True else AnyKept := True;

  X := FE_MARGIN;
  Legend(AnyNew,     clWhite,     CL_NEW_LINE, 'Campo novo', X);
  Legend(AnyKept,    CL_KEPT,     clSilver,    'Campo mantido', X);
  Legend(AnyRebound, CL_REBOUND,  clSilver,    'Campo ligado de novo', X);
  if AnyRebound then Inc(X, 20);
  Legend(True,       CL_EXISTING, clSilver,    'Outros controles', X);
  Inc(Result, 22);
  if not AnyNew then
    DrawTitle('Todos os campos já existem no formulário; nada novo será criado.',
      Result);

  { The places that get fields first, the form as an overview last. }
  for I := 0 to High(FModel.Areas) do
    DrawArea(I, Result);
end;

end.
