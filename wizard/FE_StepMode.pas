unit FE_StepMode;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls,
  FE_Types, FE_WizardModel;

type
  { Step 1 — choose between data-aware and standard components. }
  TFEStepMode = class(TFrame)
    LblTitle:     TLabel;
    GrpTipo:      TGroupBox;
    RadDataAware: TRadioButton;
    RadStandard:  TRadioButton;
  private
    FModel: TFEWizardModel;
  public
    { Call once after Create to bind the model. }
    procedure Init(AModel: TFEWizardModel);
    procedure LoadFromModel;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

implementation

{$R *.lfm}

procedure TFEStepMode.Init(AModel: TFEWizardModel);
begin
  FModel := AModel;
  LoadFromModel;
end;

procedure TFEStepMode.LoadFromModel;
begin
  RadDataAware.Checked := FModel.Mode = cmDataAware;
  RadStandard.Checked  := FModel.Mode = cmStandard;
end;

procedure TFEStepMode.SaveToModel;
begin
  if RadDataAware.Checked then
    FModel.Mode := cmDataAware
  else
    FModel.Mode := cmStandard;
end;

function TFEStepMode.Validate: Boolean;
begin
  Result := True;
end;

end.
