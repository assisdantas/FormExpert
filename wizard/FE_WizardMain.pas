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
    FDesigner:   TIDesigner;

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
    procedure WizardCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure SaveCurrentStep;
    procedure UpdateNavButtons;
    function  Accept(const AProblem: string): Boolean;
    function  ValidateCurrentStep: Boolean;
    procedure RecomputeColumnLayout;
    procedure RunGeneration;
    function  ExportJson: string;
    procedure AddDataModuleOf(const APath: string);
    procedure LoadRules;

    const STEP_COUNT = 7;
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
    destructor Destroy; override;

    { Set the form root (LookupRoot from the designer) before showing. }
    procedure SetFormRoot(ADesigner: TIDesigner; ARoot: TComponent;
      const AUnitFile: string);

    { Creates the wizard, runs it modally and frees it. }
    class function RunWizard: Boolean;
  end;

implementation

uses
  SysUtils, TypInfo, DB, LazFileUtils, Dialogs,
  FormEditingIntf, LazIDEIntf, ProjectIntf, PropEdits, SrcEditorIntf,
  FE_ComponentGenerator, FE_JsonSerializer, FE_LayoutEngine, FE_TargetFinder,
  FE_SuggestionRules, FE_FormDiff;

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

  OnCloseQuery := @WizardCloseQuery;

  FModel := TFEWizardModel.Create;
  BuildUI;
end;

destructor TFEWizardMain.Destroy;
begin
  inherited Destroy;   // frees the steps, which refer to the model
  FModel.Free;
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
  FBtnCancel.Cancel  := True;   // Esc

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

procedure TFEWizardMain.SetFormRoot(ADesigner: TIDesigner; ARoot: TComponent;
  const AUnitFile: string);
begin
  FDesigner             := ADesigner;
  FFormRoot             := ARoot;
  FModel.TargetUnitFile := AUnitFile;
  if ARoot <> nil then
    FModel.TargetFormClassName := ARoot.ClassName;
  TFEComponentGenerator.LoadControlOwners(ADesigner, FModel);
  LoadRules;
  FModel.PresetFolder := AppendPathDelim(LazarusIDE.GetPrimaryConfigPath) +
    'formexpert_presets';
  { The same list the Object Inspector offers for a DataSet property. }
  if GlobalDesignHook <> nil then
    GlobalDesignHook.GetComponentNames(GetTypeData(TDataSet.ClassInfo),
      @AddDataModuleOf);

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
  FStepFields.Init(FModel, ARoot);

  FStepLayout := TFEStepLayout.Create(Self);
  FStepLayout.Parent := FContent;
  FStepLayout.Align  := alClient;
  FStepLayout.Init(FModel, ARoot);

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

procedure TFEWizardMain.LoadRules;
begin
  FModel.RulesFile := AppendPathDelim(LazarusIDE.GetPrimaryConfigPath) +
    'formexpert_rules.json';
  try
    FModel.Rules := TFERuleBook.LoadFromFile(FModel.RulesFile);
  except
    on E: Exception do
      MessageDlg('FormExpert', 'As regras de sugestão não foram lidas: ' +
        E.Message + LineEnding + LineEnding + 'Arquivo: ' + FModel.RulesFile,
        mtWarning, [mbOK], 0);
  end;
end;

procedure TFEWizardMain.AddDataModuleOf(const APath: string);
var
  C: TComponent;
begin
  if Pos('.', APath) = 0 then Exit;   // on the form itself
  C := GlobalDesignHook.GetComponent(APath);
  if (C <> nil) and (C.Owner is TDataModule) and
     (FModel.DataModules.IndexOf(C.Owner) < 0) then
    FModel.DataModules.Add(C.Owner);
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
    1: FStepMode.LoadFromModel;
    2: FStepQuery.LoadFromModel;
    3: begin
         FModel.RefreshSuggestions;
         TFEFormDiff.AdoptClasses(FFormRoot, FModel);
         FStepFields.Refresh;
       end;
    4: FStepLayout.LoadFromModel;
    5: FStepValidation.LoadFromModel;
    6: begin
         RecomputeColumnLayout;
         TFETargetFinder.Assign(FFormRoot, FModel);
         FStepPreview.Refresh;
       end;
    7: begin
         TFEFormDiff.Compare(FFormRoot, FModel);
         FStepConfirm.Refresh;
       end;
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

{ Tells now what would make the generation refuse to start in the last step. }
function TFEWizardMain.Accept(const AProblem: string): Boolean;
begin
  Result := AProblem = '';
  if not Result then
    MessageDlg('FormExpert', AProblem, mtWarning, [mbOK], 0);
end;

function TFEWizardMain.ValidateCurrentStep: Boolean;
begin
  case FStep of
    1: Result := FStepMode.Validate;
    2: Result := FStepQuery.Validate;
    3: Result := FStepFields.Validate and
         Accept(TFEComponentGenerator.FindBadClasses(FFormRoot, FModel));
    4: Result := FStepLayout.Validate and
         Accept(TFEComponentGenerator.FindNoRoom(FFormRoot, FModel));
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

  SaveCurrentStep;
  GoToStep(FStep + 1);
end;

procedure TFEWizardMain.SaveCurrentStep;
begin
  case FStep of
    1: FStepMode.SaveToModel;
    { Step 2 saves in Validate, which has to read the fields anyway. }
    3: FStepFields.SaveToModel;
    4: FStepLayout.SaveToModel;
    5: FStepValidation.SaveToModel;
    7: FStepConfirm.SaveToModel;
  end;
end;

procedure TFEWizardMain.BtnBackClick(Sender: TObject);
begin
  if (FStep = 5) and (FStepValidation.Problem <> '') then
    if MessageDlg('FormExpert', FStepValidation.Problem + LineEnding + LineEnding +
         'Voltar mesmo assim? A mudança neste campo será descartada.',
         mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  SaveCurrentStep;
  GoToStep(FStep - 1);
end;

procedure TFEWizardMain.BtnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

{ Esc is easily pressed by accident. Before step 3 there is nothing to lose. }
procedure TFEWizardMain.WizardCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := (ModalResult = mrOK) or (FModel.QueryCount = 0) or
    (MessageDlg('FormExpert', 'Fechar o FormExpert? O que você configurou será ' +
      'perdido.', mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes);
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
  Gen:  TFEComponentGenerator;
  Done: Boolean;
  Msg:  string;
begin
  FStepConfirm.SaveToModel;
  RecomputeColumnLayout;

  Gen := TFEComponentGenerator.Create(FDesigner);
  try
    Done := Gen.Execute(FModel);
    Msg  := '';
    if Done then
      Msg := Format('%d campo(s) gerado(s), %d já existente(s) mantido(s).',
        [Gen.CreatedCount, Gen.ReusedCount]) + LineEnding;
    if Gen.ChangedCount > 0 then
      Msg := Msg + Format('%d alteração(ões) feita(s) em controles existentes.',
        [Gen.ChangedCount]) + LineEnding;
    if Done then Msg := Msg + LineEnding;
    Msg := TrimRight(Msg + Gen.Messages.Text);
  finally
    Gen.Free;
  end;

  if Done and FModel.ExportJsonAfterGenerate then
    Msg := Msg + LineEnding + LineEnding + ExportJson;

  if Done then
    MessageDlg('FormExpert', Msg, mtInformation, [mbOK], 0)
  else
    MessageDlg('FormExpert', Msg, mtError, [mbOK], 0);
  { After an error the form is as it was: stay open, so that the user can fix the
    cause without configuring everything again. }
  if Done then
    ModalResult := mrOK;
end;

{ Returns the text to show to the user. }
function TFEWizardMain.ExportJson: string;
var
  FileName: string;
  Dlg: TSaveDialog;
begin
  FileName := ChangeFileExt(FModel.TargetUnitFile, '.formexpert.json');
  if not FilenameIsAbsolute(FileName) then
  begin
    { The unit was never saved, so there is no folder to put the file in. }
    Dlg := TSaveDialog.Create(nil);
    try
      Dlg.Title      := 'Exportar configuração do FormExpert';
      Dlg.Filter     := 'Configuração do FormExpert|*.json';
      Dlg.DefaultExt := '.json';
      Dlg.FileName   := ExtractFileName(FileName);
      Dlg.Options    := Dlg.Options + [ofOverwritePrompt];
      if not Dlg.Execute then Exit('Exportação JSON cancelada.');
      FileName := Dlg.FileName;
    finally
      Dlg.Free;
    end;
  end;
  try
    TFEJsonSerializer.SaveToFile(FModel, FileName);
    Result := 'Configuração exportada: ' + FileName;
  except
    on E: Exception do
      Result := 'Erro ao exportar JSON: ' + E.Message;
  end;
end;

{ GetCurrentDesigner follows the selection, which the IDE clears on Undo.
  Without one, use the form of the unit shown in the source editor. }
function FindActiveDesigner: TIDesigner;
var
  Editor: TSourceEditorInterface;
begin
  Result := FormEditingHook.GetCurrentDesigner;
  if (Result <> nil) and (Result.LookupRoot <> nil) then Exit;

  Result := nil;
  if SourceEditorManagerIntf = nil then Exit;
  Editor := SourceEditorManagerIntf.ActiveEditor;
  if Editor = nil then Exit;
  Result := Editor.GetDesigner(False);
  { The generator goes through GlobalDesignHook, which follows the selection. }
  if (Result <> nil) and (Result.LookupRoot <> nil) and (GlobalDesignHook <> nil) then
    GlobalDesignHook.SelectOnlyThis(Result.LookupRoot);
end;

class function TFEWizardMain.RunWizard: Boolean;
var
  W:        TFEWizardMain;
  CurDsgn:  TIDesigner;
  Root:     TComponent;
  UnitFile: string;
  ProjFile: TLazProjectFile;
begin
  Result := False;

  if FormEditingHook = nil then
  begin
    MessageDlg('FormExpert', 'Nenhum form designer ativo.', mtWarning, [mbOK], 0);
    Exit;
  end;

  CurDsgn := FindActiveDesigner;
  if (CurDsgn = nil) or (CurDsgn.LookupRoot = nil) then
  begin
    MessageDlg('FormExpert',
      'Abra um formulário no designer antes de usar o FormExpert.',
      mtWarning, [mbOK], 0);
    Exit;
  end;

  Root     := CurDsgn.LookupRoot;
  if not (Root is TWinControl) then
  begin
    MessageDlg('FormExpert',
      'Só é possível gerar campos em formulários e frames.',
      mtWarning, [mbOK], 0);
    Exit;
  end;
  UnitFile := '';
  { Not the active source editor: it may show another unit. }
  ProjFile := LazarusIDE.GetProjectFileWithDesigner(CurDsgn);
  if ProjFile <> nil then
    UnitFile := ProjFile.Filename;

  W := TFEWizardMain.CreateNew(nil);
  try
    W.SetFormRoot(CurDsgn, Root, UnitFile);
    Result := W.ShowModal = mrOK;
  finally
    W.Free;
  end;
end;

end.
