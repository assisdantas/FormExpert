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
    BtnImport:    TButton;
    LblImport:    TLabel;
    GrpPreset:    TGroupBox;
    CmbPreset:    TComboBox;
    BtnApply:     TButton;
    BtnDelete:    TButton;
    LblPreset:    TLabel;
    procedure BtnImportClick(Sender: TObject);
    procedure BtnApplyClick(Sender: TObject);
    procedure BtnDeleteClick(Sender: TObject);
    procedure CmbPresetChange(Sender: TObject);
  private
    FModel: TFEWizardModel;

    procedure ListPresets;
    function  ConfirmReplace: Boolean;
  public
    { Call once after Create to bind the model. }
    procedure Init(AModel: TFEWizardModel);
    procedure LoadFromModel;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

implementation

{$R *.lfm}

uses
  Dialogs, FE_JsonSerializer, FE_Presets;

procedure TFEStepMode.Init(AModel: TFEWizardModel);
begin
  FModel := AModel;
  LoadFromModel;
end;

procedure TFEStepMode.BtnImportClick(Sender: TObject);
var
  Dlg: TOpenDialog;
begin
  Dlg := TOpenDialog.Create(nil);
  try
    Dlg.Title      := 'Importar configuração do FormExpert';
    Dlg.Filter     := 'Configuração do FormExpert|*.json|Todos os arquivos|*.*';
    Dlg.Options    := Dlg.Options + [ofFileMustExist];
    if not ConfirmReplace or not Dlg.Execute then Exit;
    try
      TFEJsonSerializer.LoadFromFile(FModel, Dlg.FileName);
      LblImport.Caption := 'Importado: ' + ExtractFileName(Dlg.FileName);
      LoadFromModel;
    except
      on E: Exception do
        MessageDlg('FormExpert', E.Message, mtError, [mbOK], 0);
    end;
  finally
    Dlg.Free;
  end;
end;

{ The first ones are the built-in presets, in their order. }
procedure TFEStepMode.ListPresets;
var
  Names: TStringList;
  Current: string;
  I: Integer;
begin
  Current := CmbPreset.Text;
  Names := TStringList.Create;
  try
    TFEPresets.List(FModel.PresetFolder, Names);
    for I := High(FE_BUILTIN_PRESETS) downto 0 do
      Names.Insert(0, FE_BUILTIN_PRESETS[I]);
    CmbPreset.Items.Assign(Names);
    CmbPreset.ItemIndex := Names.IndexOf(Current);
    if CmbPreset.ItemIndex < 0 then CmbPreset.ItemIndex := 0;
  finally
    Names.Free;
  end;
  CmbPresetChange(nil);
end;

procedure TFEStepMode.CmbPresetChange(Sender: TObject);
begin
  BtnDelete.Enabled := CmbPreset.ItemIndex > High(FE_BUILTIN_PRESETS);
end;

function TFEStepMode.ConfirmReplace: Boolean;
begin
  Result := (FModel.QueryCount = 0) or
    (MessageDlg('FormExpert', 'O que você já configurou nos campos será ' +
      'substituído. Continuar?', mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes);
end;

procedure TFEStepMode.BtnApplyClick(Sender: TObject);
var
  Preset: TFEWizardModel;
  HasFields: Boolean;
begin
  try
    HasFields := False;
    if CmbPreset.ItemIndex <= High(FE_BUILTIN_PRESETS) then
      TFEPresets.ApplyBuiltIn(FModel, CmbPreset.ItemIndex)
    else
    begin
      { Only a preset with fields replaces something the user would miss. }
      Preset := TFEWizardModel.Create;
      try
        HasFields := TFEPresets.Apply(Preset, FModel.PresetFolder, CmbPreset.Text);
        if HasFields and not ConfirmReplace then Exit;
        FModel.AssignOptions(Preset);
        if HasFields then FModel.AssignQueries(Preset);
      finally
        Preset.Free;
      end;
    end;
    LoadFromModel;
    if HasFields then
      LblPreset.Caption := 'Aplicado: ' + CmbPreset.Text +
        ', com as opções dos campos de mesmo nome.'
    else
      LblPreset.Caption := 'Aplicado: ' + CmbPreset.Text +
        '. As opções aparecem nos passos 4 e 7.';
  except
    on E: Exception do
      MessageDlg('FormExpert', E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TFEStepMode.BtnDeleteClick(Sender: TObject);
var
  FileName: string;
begin
  FileName := TFEPresets.FileNameOf(FModel.PresetFolder, CmbPreset.Text);
  if MessageDlg('FormExpert', 'Excluir o preset "' + CmbPreset.Text + '"?',
       mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  if not DeleteFile(FileName) then
    MessageDlg('FormExpert', 'Não foi possível excluir ' + FileName, mtError,
      [mbOK], 0);
  ListPresets;
end;

procedure TFEStepMode.LoadFromModel;
begin
  ListPresets;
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
