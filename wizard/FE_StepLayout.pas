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
    ChkProportional: TCheckBox;
    LblTarget:    TLabel;
    CmbTarget:    TComboBox;
    LblTargetInfo: TLabel;
  private
    FModel: TFEWizardModel;
    FTargets: TStringList;    // TargetContainer of every item of CmbTarget

    procedure LayoutChange(Sender: TObject);
  public
    destructor Destroy; override;

    { Call once after Create to bind the model and list the containers. }
    procedure Init(AModel: TFEWizardModel; AFormRoot: TComponent);
    procedure LoadFromModel;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

implementation

{$R *.lfm}

uses
  Math, FE_TargetFinder;

destructor TFEStepLayout.Destroy;
begin
  FTargets.Free;
  inherited Destroy;
end;

procedure TFEStepLayout.Init(AModel: TFEWizardModel; AFormRoot: TComponent);
begin
  FModel   := AModel;
  FTargets := TStringList.Create;
  TFETargetFinder.ListContainers(AFormRoot, FTargets, CmbTarget.Items);
  FTargets.Insert(0, '');
  FTargets.Insert(1, FE_TARGET_FORM);
  CmbTarget.Items.Insert(0, 'Automático');
  CmbTarget.Items.Insert(1, 'Formulário');
  RadTabs.OnChange := @LayoutChange;
  LoadFromModel;
end;

procedure TFEStepLayout.LayoutChange(Sender: TObject);
begin
  { The tabs layout always has a page control. The column count applies to
    every layout: it is the number of columns inside each tab or group. }
  ChkPageCtrl.Enabled := not RadTabs.Checked;
end;

procedure TFEStepLayout.LoadFromModel;
begin
  RadColumns.Checked   := FModel.LayoutMode = lmColumns;
  RadTabs.Checked      := FModel.LayoutMode = lmTabs;
  RadGroups.Checked    := FModel.LayoutMode = lmGroups;
  SpinColumns.Value    := FModel.ColumnCount;
  ChkScrollBox.Checked := FModel.UseScrollBox;
  ChkPageCtrl.Checked  := FModel.UsePageControl;
  ChkProportional.Checked := FModel.ProportionalWidth;
  { An imported configuration may name a container of another form. }
  CmbTarget.ItemIndex  := Max(FTargets.IndexOf(FModel.TargetContainer), 0);
  LayoutChange(nil);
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
  FModel.ProportionalWidth := ChkProportional.Checked;
  FModel.TargetContainer := FTargets[Max(CmbTarget.ItemIndex, 0)];
end;

function TFEStepLayout.Validate: Boolean;
begin
  SaveToModel;
  Result := True;
end;

end.
