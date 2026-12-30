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
  StrUtils, Math, LazUTF8, FE_ValidationBuilder;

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
  I, QI, FI, NameW, ClassW, LabelW: Integer;
  QConf: TFEQueryConfig;
  FM: TFEFieldMapping;
  NotWanted: string;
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
    for I := 0 to High(FModel.Areas) do
      if FModel.Areas[I].HasFields then
        SL.Add('Gerar em: ' + FModel.Areas[I].Path);
    SL.Add('');
    SL.Add(Format('Total de datasets: %d  |  Total de campos: %d',
      [FModel.QueryCount, FModel.TotalWantedCount]));
    SL.Add('');
    for QI := 0 to FModel.QueryCount - 1 do
    begin
      QConf := FModel.GetQuery(QI);
      SL.Add(Format('Dataset: %s  (%d campos)',
        [QConf.QueryComponentName, FModel.WantedCount(QI)]));
      { The memo has a fixed-width font. Pad by characters: Format counts the
        bytes of accented letters. }
      NameW  := 0;
      ClassW := 0;
      LabelW := 0;
      NotWanted := '';
      for FI := 0 to High(QConf.Fields) do
      begin
        if QConf.Fields[FI].Excluded then
        begin
          NotWanted := NotWanted + IfThen(NotWanted <> '', ', ', '') + QConf.Fields[FI].FieldName;
          Continue;
        end;
        NameW  := Max(NameW,  UTF8Length(QConf.Fields[FI].FieldName));
        ClassW := Max(ClassW, UTF8Length(QConf.Fields[FI].ComponentClass));
        LabelW := Max(LabelW, UTF8Length(QConf.Fields[FI].LabelCaption));
      end;
      for FI := 0 to High(QConf.Fields) do
      begin
        FM := QConf.Fields[FI];
        if FM.Excluded then Continue;
        SL.Add(TrimRight(Format('  %s → %s  %s%s',
          [UTF8PadRight(FM.FieldName, NameW),
           UTF8PadRight(FM.ComponentClass, ClassW),
           UTF8PadRight('"' + FM.LabelCaption + '"', LabelW + 2),
           IfThen(FM.ValidationRule.Required and
             TFEValidationBuilder.CanValidate(FM), '  [obrigatório]', '') +
           IfThen(FM.ReadOnly and (FM.ExistingComponentName = ''),
             '  [somente leitura]', '') +
           IfThen(FM.ExistingComponentName <> '',
             IfThen(FM.Rebinds, '  [liga de novo ', '  [mantém ') +
             FM.ExistingComponentName + ']', '')])));
      end;
      if NotWanted <> '' then
        SL.Add('  Fora da geração: ' + NotWanted);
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
