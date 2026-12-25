unit FE_StepConfirm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls,
  FE_Types, FE_WizardModel;

type
  { Step 7 — review summary and final generation options. }
  TFEStepConfirm = class(TFrame)
    LblTitle:      TLabel;
    MemoSummary:   TMemo;
    ChkEventStubs: TCheckBox;
    ChkValidation: TCheckBox;
    ChkExportJson: TCheckBox;
  private
    FModel: TFEWizardModel;

    procedure LoadFromModel;
    procedure RebuildSummary;
  public
    { Call once after Create to bind the model. }
    procedure Init(AModel: TFEWizardModel);
    { Call when entering this step. }
    procedure Refresh;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

implementation

{$R *.lfm}

uses
  StrUtils;

procedure TFEStepConfirm.Init(AModel: TFEWizardModel);
begin
  FModel := AModel;
end;

procedure TFEStepConfirm.LoadFromModel;
begin
  ChkEventStubs.Checked := FModel.GenerateEventStubs;
  ChkValidation.Checked := FModel.GenerateValidation;
  ChkExportJson.Checked := FModel.ExportJsonAfterGenerate;
end;

procedure TFEStepConfirm.RebuildSummary;
var
  SL: TStringList;
  QI, FI: Integer;
  QConf: TFEQueryConfig;
  FM: TFEFieldMapping;
begin
  SL := TStringList.Create;
  try
    SL.Add('Modo: ' + IfThen(FModel.Mode = cmDataAware, 'Data-aware', 'Controles comuns'));
    SL.Add(Format('Layout: %s  |  Colunas: %d  |  ScrollBox: %s  |  PageControl: %s',
      [IfThen(FModel.LayoutMode = lmColumns, 'Colunas',
        IfThen(FModel.LayoutMode = lmTabs, 'Abas', 'Grupos')),
       FModel.ColumnCount,
       IfThen(FModel.UseScrollBox,   'Sim', 'Não'),
       IfThen(FModel.UsePageControl, 'Sim', 'Não')]));
    SL.Add('');
    SL.Add(Format('Total de datasets: %d  |  Total de campos: %d',
      [FModel.QueryCount, FModel.TotalFieldCount]));
    SL.Add('');
    for QI := 0 to FModel.QueryCount - 1 do
    begin
      QConf := FModel.GetQuery(QI);
      SL.Add(Format('Dataset: %s  (%d campos)',
        [QConf.QueryComponentName, Length(QConf.Fields)]));
      for FI := 0 to High(QConf.Fields) do
      begin
        FM := QConf.Fields[FI];
        SL.Add(Format('  %-20s  →  %-22s  label: "%s"%s',
          [FM.FieldName,
           FM.ComponentClass,
           FM.LabelCaption,
           IfThen(FM.ValidationRule.Required, '  [obrigatório]', '') +
           IfThen(FM.ExistingComponentName <> '',
             '  [mantém ' + FM.ExistingComponentName + ']', '')]));
      end;
      SL.Add('');
    end;
    MemoSummary.Lines.Assign(SL);
  finally
    SL.Free;
  end;
end;

procedure TFEStepConfirm.Refresh;
begin
  LoadFromModel;
  RebuildSummary;
end;

procedure TFEStepConfirm.SaveToModel;
begin
  FModel.GenerateEventStubs      := ChkEventStubs.Checked;
  FModel.GenerateValidation      := ChkValidation.Checked;
  FModel.ExportJsonAfterGenerate := ChkExportJson.Checked;
end;

function TFEStepConfirm.Validate: Boolean;
begin
  SaveToModel;
  Result := True;
end;

end.
