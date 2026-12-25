unit FE_PreviewRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, Graphics, Controls, ExtCtrls,
  FE_Types, FE_WizardModel, FE_LayoutEngine;

type
  { Paints a mock of the generated form onto a TPaintBox, from the same
    TFELayoutPlan the generator uses. Tabs are drawn one below the other.
    Call Render whenever the model changes. }
  TFEPreviewRenderer = class
  private
    FPaintBox: TPaintBox;
    FModel:    TFEWizardModel;
    FPlan:     TFELayoutPlan;

    procedure PaintHandler(Sender: TObject);
    procedure DrawItem(ACanvas: TCanvas; const AItem: TFELayoutItem;
      ADX, ADY: Integer);
  public
    constructor Create(APaintBox: TPaintBox; AModel: TFEWizardModel);
    procedure Render;
    procedure DrawTo(ACanvas: TCanvas; AWidth, AHeight: Integer);
  end;

implementation

uses
  Types, Math;

const
  PAGE_HEADER_H = 24;
  PAGE_GAP      = 12;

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
  FPlan := TFELayoutEngine.BuildPlan(FModel);
  H := FE_MARGIN;
  for I := 0 to High(FPlan.Pages) do
  begin
    Inc(H, FPlan.Pages[I].ContentHeight + PAGE_GAP);
    if FPlan.UseTabs then Inc(H, PAGE_HEADER_H);
  end;
  { The scroll box around the paint box follows its size. }
  FPaintBox.SetBounds(FPaintBox.Left, FPaintBox.Top,
    FModel.TargetWidth + 2 * FE_MARGIN, Max(H, 60));
  FPaintBox.Invalidate;
end;

procedure TFEPreviewRenderer.DrawItem(ACanvas: TCanvas;
  const AItem: TFELayoutItem; ADX, ADY: Integer);
var
  FM: TFEFieldMapping;
  R: TRect;
begin
  FM := FModel.GetQuery(AItem.QueryIndex).Fields[AItem.FieldIndex];

  ACanvas.Font.Size := 8;
  if AItem.HasLabel then
  begin
    R := AItem.LabelRect;
    Types.OffsetRect(R, ADX, ADY);
    ACanvas.Brush.Style := bsClear;
    ACanvas.Font.Color  := clBlack;
    ACanvas.TextRect(R, R.Left, R.Top + 2, FM.LabelCaption);
  end;

  R := AItem.CtrlRect;
  Types.OffsetRect(R, ADX, ADY);
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := clWhite;
  ACanvas.Pen.Color   := clGray;
  ACanvas.Rectangle(R);
  ACanvas.Brush.Style := bsClear;
  if AItem.HasLabel then
  begin
    ACanvas.Font.Color := clGray;
    ACanvas.TextRect(R, R.Left + 3, R.Top + 3, FM.ComponentClass);
  end
  else
  begin
    ACanvas.Font.Color := clBlack;
    ACanvas.TextRect(R, R.Left + 3, R.Top + 3,
      FM.LabelCaption + ' (' + FM.ComponentClass + ')');
  end;
end;

procedure TFEPreviewRenderer.PaintHandler(Sender: TObject);
begin
  DrawTo(FPaintBox.Canvas, FPaintBox.Width, FPaintBox.Height);
end;

procedure TFEPreviewRenderer.DrawTo(ACanvas: TCanvas; AWidth, AHeight: Integer);
var
  PI, GI, II, CurY: Integer;
  R: TRect;
begin
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := $00F0F0F0;
  ACanvas.FillRect(Rect(0, 0, AWidth, AHeight));
  ACanvas.Font.Style := [];
  ACanvas.Font.Color := clBlack;

  if Length(FPlan.Pages) = 0 then
  begin
    ACanvas.TextOut(FE_MARGIN, FE_MARGIN,
      'Todos os campos já existem no formulário; nada novo será criado.');
    Exit;
  end;

  CurY := 0;
  for PI := 0 to High(FPlan.Pages) do
  begin
    if FPlan.UseTabs then
    begin
      ACanvas.Brush.Style := bsClear;
      ACanvas.Font.Style  := [fsBold];
      ACanvas.Font.Size   := 9;
      ACanvas.Font.Color  := clBlack;
      ACanvas.TextOut(FE_MARGIN, CurY + 4, '[' + FPlan.Pages[PI].Caption + ']');
      ACanvas.Font.Style  := [];
      Inc(CurY, PAGE_HEADER_H);
    end;

    for GI := 0 to High(FPlan.Pages[PI].Groups) do
      with FPlan.Pages[PI].Groups[GI] do
      begin
        R := Bounds;
        Types.OffsetRect(R, 0, CurY);
        if Caption <> '' then
        begin
          ACanvas.Brush.Style := bsClear;
          ACanvas.Pen.Color   := clSilver;
          ACanvas.Rectangle(R.Left, R.Top + 8, R.Right, R.Bottom);
          ACanvas.Brush.Style := bsSolid;
          ACanvas.Brush.Color := $00F0F0F0;
          ACanvas.Font.Size   := 8;
          ACanvas.Font.Color  := clBlack;
          ACanvas.TextOut(R.Left + 8, R.Top, ' ' + Caption + ' ');
          Inc(R.Left, FE_GROUP_FRAME);
          Inc(R.Top, FE_GROUP_HEAD_H);
        end;
        for II := 0 to High(Items) do
          DrawItem(ACanvas, Items[II], R.Left, R.Top);
      end;
    Inc(CurY, FPlan.Pages[PI].ContentHeight + PAGE_GAP);
  end;
end;

end.
