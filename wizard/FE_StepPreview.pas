unit FE_StepPreview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Graphics,
  FE_Types, FE_WizardModel, FE_PreviewRenderer;

type
  { Step 6 — visual preview of the form that will be generated. }
  TFEStepPreview = class(TFrame)
    LblTitle:      TLabel;
    ScrollPreview: TScrollBox;
    PaintPreview:  TPaintBox;
  private
    FModel:    TFEWizardModel;
    FRenderer: TFEPreviewRenderer;
  public
    destructor Destroy; override;

    { Call once after Create to bind the model and create the renderer. }
    procedure Init(AModel: TFEWizardModel);
    { Call when entering this step to refresh the preview. }
    procedure Refresh;
  end;

implementation

{$R *.lfm}

destructor TFEStepPreview.Destroy;
begin
  FRenderer.Free;
  inherited;
end;

procedure TFEStepPreview.Init(AModel: TFEWizardModel);
begin
  FModel    := AModel;
  FRenderer := TFEPreviewRenderer.Create(PaintPreview, FModel);
  FRenderer.FormWidth := 560;
end;

procedure TFEStepPreview.Refresh;
begin
  if FRenderer <> nil then
    FRenderer.Render;
end;

end.
