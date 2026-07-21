unit FE_StepLayout;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Spin,
  FE_Types, FE_WizardModel;

type
  { Step 4 — layout options: columns, tabs, groups, ScrollBox. }
  TFEStepLayout = class(TFrame)
    GrpLayout:    TGroupBox;
    RadColumns:   TRadioButton;
    LblColCount:  TLabel;
    SpinColumns:  TSpinEdit;
    RadTabs:      TRadioButton;
    RadGroups:    TRadioButton;
    GrpOpts:      TGroupBox;
    ChkScrollBox: TCheckBox;
    ChkPageCtrl:  TCheckBox;
  private
    FModel: TFEWizardModel;

    procedure RadColumnsChange(Sender: TObject);
    procedure UpdateEnabledState;
  public
    { Call once after Create to bind the model. }
    procedure Init(AModel: TFEWizardModel);
    procedure LoadFromModel;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

implementation

{$R *.lfm}

procedure TFEStepLayout.Init(AModel: TFEWizardModel);
begin
  FModel := AModel;
  RadColumns.OnChange := @RadColumnsChange;
  RadTabs.OnChange    := @RadColumnsChange;
  RadGroups.OnChange  := @RadColumnsChange;
  LoadFromModel;
end;

procedure TFEStepLayout.RadColumnsChange(Sender: TObject);
begin
  UpdateEnabledState;
end;

procedure TFEStepLayout.UpdateEnabledState;
begin
  SpinColumns.Enabled := RadColumns.Checked;
end;

procedure TFEStepLayout.LoadFromModel;
begin
  RadColumns.Checked   := FModel.LayoutMode = lmColumns;
  RadTabs.Checked      := FModel.LayoutMode = lmTabs;
  RadGroups.Checked    := FModel.LayoutMode = lmGroups;
  SpinColumns.Value    := FModel.ColumnCount;
  ChkScrollBox.Checked := FModel.UseScrollBox;
  ChkPageCtrl.Checked  := FModel.UsePageControl;
  UpdateEnabledState;
end;

procedure TFEStepLayout.SaveToModel;
begin
  if RadTabs.Checked then
    FModel.LayoutMode := lmTabs
  else if RadGroups.Checked then
    FModel.LayoutMode := lmGroups
  else
    FModel.LayoutMode := lmColumns;

  FModel.ColumnCount    := SpinColumns.Value;
  FModel.UseScrollBox   := ChkScrollBox.Checked;
  FModel.UsePageControl := ChkPageCtrl.Checked;
end;

function TFEStepLayout.Validate: Boolean;
begin
  SaveToModel;
  Result := True;
end;

end.
