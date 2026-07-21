unit FE_PreviewRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, Graphics, Controls, ExtCtrls,
  FE_Types, FE_WizardModel, FE_LayoutEngine;

type
  { Paints a visual mock of the generated form onto a TPaintBox.
    Call Render whenever the model changes. }
  TFEPreviewRenderer = class
  private
    FPaintBox:  TPaintBox;
    FModel:     TFEWizardModel;
    FFormWidth: Integer;

    procedure PaintHandler(Sender: TObject);
    procedure DrawStep(ACanvas: TCanvas; const AMapping: TFEFieldMapping;
      X, Y: Integer);
  public
    constructor Create(APaintBox: TPaintBox; AModel: TFEWizardModel);
    procedure Render;

    property FormWidth: Integer read FFormWidth write FFormWidth;
  end;

implementation

uses
  SysUtils, StrUtils, Types;

constructor TFEPreviewRenderer.Create(APaintBox: TPaintBox;
  AModel: TFEWizardModel);
begin
  inherited Create;
  FPaintBox  := APaintBox;
  FModel     := AModel;
  FFormWidth := 500;
  FPaintBox.OnPaint := @PaintHandler;
end;

procedure TFEPreviewRenderer.Render;
begin
  FPaintBox.Invalidate;
end;

procedure TFEPreviewRenderer.DrawStep(ACanvas: TCanvas;
  const AMapping: TFEFieldMapping; X, Y: Integer);
var
  LblR, CtrlR: TRect;
begin
  { Label }
  LblR := Rect(X, Y, X + AMapping.Width, Y + FE_LABEL_H);
  ACanvas.Font.Style := [];
  ACanvas.Font.Size  := 8;
  ACanvas.TextRect(LblR, LblR.Left + 2, LblR.Top + 2, AMapping.LabelCaption);

  { Control rectangle }
  CtrlR := Rect(X, Y + FE_LABEL_H + 2,
                X + AMapping.Width, Y + FE_LABEL_H + 2 + AMapping.Height);
  ACanvas.Brush.Color := clWhite;
  ACanvas.Pen.Color   := clGray;
  ACanvas.Rectangle(CtrlR);

  { Component class name inside the rectangle }
  ACanvas.Font.Color := clGray;
  ACanvas.Font.Size  := 7;
  ACanvas.TextRect(CtrlR, CtrlR.Left + 3, CtrlR.Top + 3, AMapping.ComponentClass);
  ACanvas.Font.Color := clBlack;
end;

procedure TFEPreviewRenderer.PaintHandler(Sender: TObject);
var
  C: TCanvas;
  QI, FI, RowInCol, ColIdx: Integer;
  X, Y: Integer;
  QConf: TFEQueryConfig;
  CurY: Integer;
  TabLabel: string;
begin
  C := FPaintBox.Canvas;
  C.Brush.Color := $00F0F0F0;
  C.FillRect(FPaintBox.ClientRect);
  C.Font.Name := 'Segoe UI';

  CurY := FE_MARGIN;

  for QI := 0 to FModel.QueryCount - 1 do
  begin
    QConf := FModel.GetQuery(QI);

    { Draw query label when multiple queries or tabs mode }
    if (FModel.QueryCount > 1) or (FModel.LayoutMode = lmTabs) then
    begin
      TabLabel := IfThen(QConf.TabCaption <> '', QConf.TabCaption,
        QConf.QueryComponentName);
      C.Font.Style := [fsBold];
      C.Font.Size  := 9;
      C.TextOut(FE_MARGIN, CurY, '[' + TabLabel + ']');
      Inc(CurY, 20);
      C.Font.Style := [];
    end;

    { Count how many rows each column has to figure per-column Y }
    if Length(QConf.Fields) = 0 then Continue;

    for FI := 0 to High(QConf.Fields) do
    begin
      ColIdx   := QConf.Fields[FI].ColumnIndex;
      RowInCol := 0;
      if FModel.ColumnCount > 0 then
        RowInCol := FI div FModel.ColumnCount;

      X := TFELayoutEngine.ColX(ColIdx, FModel.ColumnCount, FFormWidth);
      Y := CurY + TFELayoutEngine.RowY(RowInCol);

      DrawStep(C, QConf.Fields[FI], X, Y);
    end;

    Inc(CurY, TFELayoutEngine.TotalHeight(QConf.Fields,
      FModel.ColumnCount, FFormWidth) + FE_MARGIN);
  end;
end;

end.
