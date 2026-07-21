unit FE_WizardMain;

{$mode objfpc}{$H+}

interface

uses
  Classes, Controls, Forms, StdCtrls, ExtCtrls,
  FE_Types, FE_WizardModel, Graphics,
  FE_StepMode, FE_StepQuery, FE_StepFields, FE_StepLayout,
  FE_StepValidation, FE_StepPreview, FE_StepConfirm;

type
  TFEWizardMain = class(TForm)
  private
    FModel:      TFEWizardModel;
    FStep:       Integer;
    FFormRoot:   TComponent;

    { Steps (TFrame subclasses) }
    FStepMode:       TFEStepMode;
    FStepQuery:      TFEStepQuery;
    FStepFields:     TFEStepFields;
    FStepLayout:     TFEStepLayout;
    FStepValidation: TFEStepValidation;
    FStepPreview:    TFEStepPreview;
    FStepConfirm:    TFEStepConfirm;

    { Shell controls }
    FBreadcrumb: TPanel;
    FStepChips:  array[1..7] of TLabel;
    FHeaderSep:  TBevel;
    FNavSep:     TBevel;
    FNavPanel:   TPanel;
    FBtnBack:    TButton;
    FBtnNext:    TButton;
    FBtnCancel:  TButton;
    FContent:    TPanel;

    procedure BuildUI;
    procedure BuildBreadcrumb;
    procedure BreadcrumbResize(Sender: TObject);
    procedure UpdateBreadcrumb(AStep: Integer);
    procedure GoToStep(AStep: Integer);
    procedure ShowStep(AStep: Integer);
    procedure BtnNextClick(Sender: TObject);
    procedure BtnBackClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
    procedure UpdateNavButtons;
    function  ValidateCurrentStep: Boolean;
    procedure RecomputeColumnLayout;
    procedure RunGeneration;

    const STEP_COUNT = 7;
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
    destructor Destroy; override;

    { Set the form root (LookupRoot from the designer) before showing. }
    procedure SetFormRoot(ARoot: TComponent; const AUnitFile: string);

    { Creates the wizard, runs it modally and frees it. }
    class function RunWizard: Boolean;
  end;

implementation

uses
  SysUtils, StrUtils, Dialogs,
  FormEditingIntf, LazIDEIntf, SrcEditorIntf,
  FE_ComponentGenerator, FE_JsonSerializer, FE_LayoutEngine;

const
  StepTitles: array[1..7] of string = (
    'Passo 1 de 7 — Tipo de componente',
    'Passo 2 de 7 — Selecionar dataset',
    'Passo 3 de 7 — Mapeamento de campos',
    'Passo 4 de 7 — Layout',
    'Passo 5 de 7 — Validação',
    'Passo 6 de 7 — Pré-visualização',
    'Passo 7 de 7 — Confirmação'
  );
  StepShortNames: array[1..7] of string = (
    'Modo', 'Dataset', 'Campos', 'Layout', 'Validação', 'Preview', 'Confirmar'
  );

constructor TFEWizardMain.CreateNew(AOwner: TComponent; Num: Integer);
begin
  inherited CreateNew(AOwner, Num);
  Caption      := 'FormExpert';
  Width        := 760;
  Height       := 580;
  Constraints.MinWidth  := 640;
  Constraints.MinHeight := 480;
  Position     := poScreenCenter;
  BorderStyle  := bsSizeable;

  FModel := TFEWizardModel.Create;
  BuildUI;
end;

destructor TFEWizardMain.Destroy;
begin
  FModel.Free;
  inherited;
end;

procedure TFEWizardMain.BuildUI;
begin
  BuildBreadcrumb;

  FHeaderSep := TBevel.Create(Self);
  FHeaderSep.Parent := Self;
  FHeaderSep.Align  := alTop;
  FHeaderSep.Height := 2;
  FHeaderSep.Shape  := bsTopLine;

  FContent            := TPanel.Create(Self);
  FContent.Parent     := Self;
  FContent.Align      := alClient;
  FContent.BevelOuter := bvNone;
  FContent.Caption    := '';
  FContent.BorderSpacing.Around := 12;

  FNavSep := TBevel.Create(Self);
  FNavSep.Parent := Self;
  FNavSep.Align  := alBottom;
  FNavSep.Height := 2;
  FNavSep.Shape  := bsTopLine;

  FNavPanel            := TPanel.Create(Self);
  FNavPanel.Parent     := Self;
  FNavPanel.Align      := alBottom;
  FNavPanel.Height     := 48;
  FNavPanel.BevelOuter := bvNone;
  FNavPanel.Caption    := '';

  FBtnCancel         := TButton.Create(FNavPanel);
  FBtnCancel.Parent  := FNavPanel;
  FBtnCancel.Caption := 'Cancelar';
  FBtnCancel.SetBounds(16, 9, 100, 30);
  FBtnCancel.Anchors := [akLeft, akTop];
  FBtnCancel.OnClick := @BtnCancelClick;

  FBtnBack         := TButton.Create(FNavPanel);
  FBtnBack.Parent  := FNavPanel;
  FBtnBack.Caption := '< Anterior';
  FBtnBack.SetBounds(FNavPanel.ClientWidth - 228, 9, 100, 30);
  FBtnBack.Anchors := [akRight, akTop];
  FBtnBack.OnClick := @BtnBackClick;

  FBtnNext         := TButton.Create(FNavPanel);
  FBtnNext.Parent  := FNavPanel;
  FBtnNext.Caption := 'Próximo >';
  FBtnNext.SetBounds(FNavPanel.ClientWidth - 116, 9, 100, 30);
  FBtnNext.Anchors := [akRight, akTop];
  FBtnNext.OnClick := @BtnNextClick;
  FBtnNext.Default := True;
end;

procedure TFEWizardMain.BuildBreadcrumb;
var
  I: Integer;
begin
  FBreadcrumb            := TPanel.Create(Self);
  FBreadcrumb.Parent     := Self;
  FBreadcrumb.Align      := alTop;
  FBreadcrumb.Height     := 36;
  FBreadcrumb.BevelOuter := bvNone;
  FBreadcrumb.Caption    := '';
  FBreadcrumb.Color      := clBtnFace;
  FBreadcrumb.OnResize   := @BreadcrumbResize;

  for I := 1 to STEP_COUNT do
  begin
    FStepChips[I]            := TLabel.Create(Self);
    FStepChips[I].Parent     := FBreadcrumb;
    FStepChips[I].AutoSize   := False;
    FStepChips[I].Alignment  := taCenter;
    FStepChips[I].Layout     := tlCenter;
    FStepChips[I].Caption    := IntToStr(I) + '. ' + StepShortNames[I];
  end;

  BreadcrumbResize(nil);
end;

procedure TFEWizardMain.BreadcrumbResize(Sender: TObject);
var
  I, ChipW: Integer;
begin
  if FBreadcrumb = nil then Exit;
  ChipW := FBreadcrumb.ClientWidth div STEP_COUNT;
  for I := 1 to STEP_COUNT do
    FStepChips[I].SetBounds((I - 1) * ChipW, 0, ChipW, FBreadcrumb.ClientHeight);
end;

procedure TFEWizardMain.UpdateBreadcrumb(AStep: Integer);
var
  I: Integer;
begin
  for I := 1 to STEP_COUNT do
  begin
    if I = AStep then
    begin
      FStepChips[I].Font.Style := [fsBold];
      FStepChips[I].Font.Color := clHighlight;
      FStepChips[I].Caption    := IntToStr(I) + '. ' + StepShortNames[I];
    end
    else if I < AStep then
    begin
      FStepChips[I].Font.Style := [];
      FStepChips[I].Font.Color := clGreen;
      FStepChips[I].Caption    := '✓ ' + StepShortNames[I];
    end
    else
    begin
      FStepChips[I].Font.Style := [];
      FStepChips[I].Font.Color := clGrayText;
      FStepChips[I].Caption    := IntToStr(I) + '. ' + StepShortNames[I];
    end;
  end;
end;

procedure TFEWizardMain.SetFormRoot(ARoot: TComponent; const AUnitFile: string);
begin
  FFormRoot             := ARoot;
  FModel.TargetUnitFile := AUnitFile;
  if ARoot <> nil then
    FModel.TargetFormClassName := ARoot.ClassName;

  { Create TFrame instances, parent them into the content area }
  FStepMode := TFEStepMode.Create(Self);
  FStepMode.Parent := FContent;
  FStepMode.Align  := alClient;
  FStepMode.Init(FModel);

  FStepQuery := TFEStepQuery.Create(Self);
  FStepQuery.Parent := FContent;
  FStepQuery.Align  := alClient;
  FStepQuery.Init(FModel, ARoot);

  FStepFields := TFEStepFields.Create(Self);
  FStepFields.Parent := FContent;
  FStepFields.Align  := alClient;
  FStepFields.Init(FModel);

  FStepLayout := TFEStepLayout.Create(Self);
  FStepLayout.Parent := FContent;
  FStepLayout.Align  := alClient;
  FStepLayout.Init(FModel);

  FStepValidation := TFEStepValidation.Create(Self);
  FStepValidation.Parent := FContent;
  FStepValidation.Align  := alClient;
  FStepValidation.Init(FModel);

  FStepPreview := TFEStepPreview.Create(Self);
  FStepPreview.Parent := FContent;
  FStepPreview.Align  := alClient;
  FStepPreview.Init(FModel);

  FStepConfirm := TFEStepConfirm.Create(Self);
  FStepConfirm.Parent := FContent;
  FStepConfirm.Align  := alClient;
  FStepConfirm.Init(FModel);

  GoToStep(1);
end;

procedure TFEWizardMain.ShowStep(AStep: Integer);
begin
  if FStepMode       <> nil then FStepMode.Visible       := (AStep = 1);
  if FStepQuery      <> nil then FStepQuery.Visible      := (AStep = 2);
  if FStepFields     <> nil then FStepFields.Visible     := (AStep = 3);
  if FStepLayout     <> nil then FStepLayout.Visible     := (AStep = 4);
  if FStepValidation <> nil then FStepValidation.Visible := (AStep = 5);
  if FStepPreview    <> nil then FStepPreview.Visible    := (AStep = 6);
  if FStepConfirm    <> nil then FStepConfirm.Visible    := (AStep = 7);
end;

procedure TFEWizardMain.GoToStep(AStep: Integer);
begin
  if (AStep < 1) or (AStep > STEP_COUNT) then Exit;

  case AStep of
    3: begin
         FModel.RefreshSuggestions;
         FStepFields.Refresh;
       end;
    4: FStepLayout.LoadFromModel;
    5: begin
         FStepLayout.SaveToModel;
         FStepValidation.LoadFromModel;
       end;
    6: begin
         FStepLayout.SaveToModel;
         RecomputeColumnLayout;
         FStepPreview.Refresh;
       end;
    7: FStepConfirm.Refresh;
  end;

  FStep := AStep;
  Caption := 'FormExpert — ' + StepTitles[AStep];
  UpdateBreadcrumb(AStep);
  ShowStep(AStep);
  UpdateNavButtons;
end;

procedure TFEWizardMain.UpdateNavButtons;
begin
  FBtnBack.Enabled := FStep > 1;
  if FStep = STEP_COUNT then
    FBtnNext.Caption := 'Gerar'
  else
    FBtnNext.Caption := 'Próximo >';
end;

function TFEWizardMain.ValidateCurrentStep: Boolean;
begin
  case FStep of
    1: Result := FStepMode.Validate;
    2: Result := FStepQuery.Validate;
    3: Result := FStepFields.Validate;
    4: Result := FStepLayout.Validate;
    5: Result := FStepValidation.Validate;
    6: Result := True;
    7: Result := FStepConfirm.Validate;
  else
    Result := True;
  end;
end;

procedure TFEWizardMain.BtnNextClick(Sender: TObject);
begin
  if not ValidateCurrentStep then Exit;

  if FStep = STEP_COUNT then
  begin
    RunGeneration;
    Exit;
  end;

  case FStep of
    1: FStepMode.SaveToModel;
    2: FStepQuery.SaveToModel;
    3: FStepFields.SaveToModel;
    4: FStepLayout.SaveToModel;
    5: FStepValidation.SaveToModel;
  end;

  GoToStep(FStep + 1);
end;

procedure TFEWizardMain.BtnBackClick(Sender: TObject);
begin
  GoToStep(FStep - 1);
end;

procedure TFEWizardMain.BtnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TFEWizardMain.RecomputeColumnLayout;
var
  QI:    Integer;
  QConf: TFEQueryConfig;
begin
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    QConf := FModel.GetQuery(QI);
    TFELayoutEngine.ComputeColumns(QConf.Fields, FModel.ColumnCount);
    FModel.SetQuery(QI, QConf);
  end;
end;

procedure TFEWizardMain.RunGeneration;
var
  Gen:        TFEComponentGenerator;
  ExportFile: string;
begin
  FStepConfirm.SaveToModel;

  RecomputeColumnLayout;

  Gen := TFEComponentGenerator.Create;
  try
    Gen.Execute(FModel);
  finally
    Gen.Free;
  end;

  if FModel.ExportJsonAfterGenerate then
  begin
    ExportFile := ChangeFileExt(FModel.TargetUnitFile, '.formexpert.json');
    try
      TFEJsonSerializer.SaveToFile(FModel, ExportFile);
      ShowMessage('Configuração exportada: ' + ExportFile);
    except
      on E: Exception do
        ShowMessage('Erro ao exportar JSON: ' + E.Message);
    end;
  end;

  ShowMessage('FormExpert: componentes gerados com sucesso!');
  ModalResult := mrOK;
end;

class function TFEWizardMain.RunWizard: Boolean;
var
  W:        TFEWizardMain;
  CurDsgn:  TIDesigner;
  Root:     TComponent;
  UnitFile: string;
  ActiveEd: TSourceEditorInterface;
begin
  Result := False;

  if FormEditingHook = nil then
  begin
    ShowMessage('FormExpert: nenhum form designer ativo.');
    Exit;
  end;

  CurDsgn := FormEditingHook.GetCurrentDesigner;
  if (CurDsgn = nil) or (CurDsgn.LookupRoot = nil) then
  begin
    ShowMessage('FormExpert: abra um formulário no designer antes de usar o FormExpert.');
    Exit;
  end;

  Root     := CurDsgn.LookupRoot;
  UnitFile := '';
  if SourceEditorManagerIntf <> nil then
  begin
    ActiveEd := SourceEditorManagerIntf.ActiveEditor;
    if ActiveEd <> nil then
      UnitFile := ActiveEd.FileName;
  end;

  W := TFEWizardMain.CreateNew(nil);
  try
    W.SetFormRoot(Root, UnitFile);
    Result := W.ShowModal = mrOK;
  finally
    W.Free;
  end;
end;

end.
