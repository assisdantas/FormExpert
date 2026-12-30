unit FE_PresetDialog;

{$mode objfpc}{$H+}

{ Asks for the name of a new preset and saves it. Built in code, like the wizard
  form. }

interface

uses
  Classes, Forms, Controls, StdCtrls, FE_WizardModel;

type
  TFEPresetDialog = class(TForm)
  private
    FModel:  TFEWizardModel;
    FName:   TComboBox;
    FFields: TCheckBox;
    procedure SaveClick(Sender: TObject);
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;

    { True if a preset was saved. }
    class function SavePreset(AModel: TFEWizardModel): Boolean;
  end;

implementation

uses
  SysUtils, Dialogs, FE_Presets;

constructor TFEPresetDialog.CreateNew(AOwner: TComponent; Num: Integer);
var
  Lbl: TLabel;
  Btn: TButton;
begin
  inherited CreateNew(AOwner, Num);
  Caption     := 'Salvar preset';
  Position    := poOwnerFormCenter;
  BorderStyle := bsDialog;
  SetBounds(0, 0, 440, 172);

  Lbl := TLabel.Create(Self);
  Lbl.Parent  := Self;
  Lbl.Caption := 'Nome:';
  Lbl.SetBounds(16, 20, 50, 18);

  { The list lets the user pick a preset to save over. }
  FName := TComboBox.Create(Self);
  FName.Parent := Self;
  FName.SetBounds(72, 16, 352, 23);

  FFields := TCheckBox.Create(Self);
  FFields.Parent  := Self;
  FFields.Checked := True;
  FFields.Caption := 'Incluir as opções dos campos (rótulos, componentes, validação)';
  FFields.SetBounds(16, 52, 408, 22);

  Lbl := TLabel.Create(Self);
  Lbl.Parent  := Self;
  Lbl.Caption := 'Elas valem para campos com o mesmo nome em qualquer dataset.';
  Lbl.SetBounds(34, 76, 390, 18);

  Btn := TButton.Create(Self);
  Btn.Parent  := Self;
  Btn.Caption := 'Salvar';
  Btn.Default := True;
  Btn.OnClick := @SaveClick;
  Btn.SetBounds(234, 124, 90, 28);

  Btn := TButton.Create(Self);
  Btn.Parent  := Self;
  Btn.Caption := 'Cancelar';
  Btn.Cancel  := True;
  Btn.ModalResult := mrCancel;
  Btn.SetBounds(334, 124, 90, 28);
end;

procedure TFEPresetDialog.SaveClick(Sender: TObject);
var
  NewName, Problem: string;
begin
  NewName := Trim(FName.Text);
  Problem := TFEPresets.NameProblem(NewName);
  if Problem <> '' then
  begin
    MessageDlg('FormExpert', Problem, mtWarning, [mbOK], 0);
    Exit;
  end;
  if FileExists(TFEPresets.FileNameOf(FModel.PresetFolder, NewName)) and
     (MessageDlg('FormExpert', 'Já existe um preset "' + NewName +
       '". Substituir?', mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes) then
    Exit;
  try
    TFEPresets.Save(FModel, FModel.PresetFolder, NewName, FFields.Checked);
    ModalResult := mrOK;
  except
    on E: Exception do
      MessageDlg('FormExpert', 'O preset não foi salvo: ' + E.Message, mtError,
        [mbOK], 0);
  end;
end;

class function TFEPresetDialog.SavePreset(AModel: TFEWizardModel): Boolean;
var
  Dlg: TFEPresetDialog;
begin
  Dlg := TFEPresetDialog.CreateNew(nil);
  try
    Dlg.FModel := AModel;
    TFEPresets.List(AModel.PresetFolder, Dlg.FName.Items);
    Result := Dlg.ShowModal = mrOK;
  finally
    Dlg.Free;
  end;
end;

end.
