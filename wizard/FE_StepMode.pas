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
    procedure BtnImportClick(Sender: TObject);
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

uses
  Dialogs, FE_JsonSerializer;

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
    if not Dlg.Execute then Exit;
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
