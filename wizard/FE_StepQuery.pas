unit FE_StepQuery;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, CheckLst, DB,
  FE_Types, FE_WizardModel;

type
  { Step 2 — select one or more TDataSet components from the active form. }
  TFEStepQuery = class(TFrame)
    LblTitle:     TLabel;
    ListDatasets: TCheckListBox;
    LblHint:      TLabel;
  private
    FModel: TFEWizardModel;
    FRoot:  TComponent;

    procedure BuildList(ARoot: TComponent);
  public
    { Call once after Create to bind the model and populate the dataset list. }
    procedure Init(AModel: TFEWizardModel; AFormRoot: TComponent);
    procedure LoadFromModel;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

implementation

{$R *.lfm}

uses
  Dialogs, StrUtils, FE_QueryInspector;

procedure TFEStepQuery.Init(AModel: TFEWizardModel; AFormRoot: TComponent);
begin
  FModel := AModel;
  FRoot  := AFormRoot;
  BuildList(AFormRoot);
  LoadFromModel;
end;

procedure TFEStepQuery.BuildList(ARoot: TComponent);
var
  Found: TStringList;
  I: Integer;
begin
  ListDatasets.Clear;

  Found := TFEQueryInspector.FindDatasets(ARoot, FModel.DataModules);
  try
    for I := 0 to Found.Count - 1 do
    begin
      ListDatasets.Items.AddObject(Found[I], Found.Objects[I]);
    end;
  finally
    Found.Free;
  end;

  if ListDatasets.Count = 0 then
  begin
    ListDatasets.Items.Add('(nenhum TDataSet no formulário nem nos DataModules abertos)');
    ListDatasets.ItemEnabled[0] := False;
  end;
end;

procedure TFEStepQuery.LoadFromModel;
var
  I, J: Integer;
  QConf: TFEQueryConfig;
begin
  for I := 0 to ListDatasets.Items.Count - 1 do
  begin
    ListDatasets.Checked[I] := False;
    for J := 0 to FModel.QueryCount - 1 do
    begin
      QConf := FModel.GetQuery(J);
      if QConf.QueryComponentName = ListDatasets.Items[I] then
      begin
        ListDatasets.Checked[I] := True;
        Break;
      end;
    end;
  end;
end;

{ Reads the fields again, but keeps what the user already configured for them
  in this wizard run or in the imported JSON. }
procedure TFEStepQuery.SaveToModel;
var
  Old: array of TFEQueryConfig;
  Used: array of Boolean;

  function FindField(const AQConf: TFEQueryConfig; const AName: string): Integer;
  begin
    Result := High(AQConf.Fields);
    while (Result >= 0) and not SameText(AQConf.Fields[Result].FieldName, AName) do
      Dec(Result);
  end;

  { By name; after an import also a config whose dataset is not on this form and
    that has a field in common. }
  function FindOld(const ANew: TFEQueryConfig): Integer;
  var
    K, F: Integer;
  begin
    for K := 0 to High(Old) do
      if SameText(Old[K].QueryComponentName, ANew.QueryComponentName) then
        Exit(K);
    if FModel.Imported then
      for K := 0 to High(Old) do
        if not Used[K] and
           (ListDatasets.Items.IndexOf(Old[K].QueryComponentName) < 0) then
          for F := 0 to High(ANew.Fields) do
            if FindField(Old[K], ANew.Fields[F].FieldName) >= 0 then
              Exit(K);
    Result := -1;
  end;

var
  I, F, O, OF_: Integer;
  DS: TDataSet;
  QConf: TFEQueryConfig;
  Kind: TFEFieldKind;
begin
  SetLength(Old, FModel.QueryCount);
  SetLength(Used, FModel.QueryCount);
  for I := 0 to High(Old) do
  begin
    Old[I]  := FModel.GetQuery(I);
    Used[I] := False;
  end;

  FModel.ClearQueries;
  for I := 0 to ListDatasets.Count - 1 do
  begin
    if not ListDatasets.Checked[I] then Continue;
    if ListDatasets.Items.Objects[I] = nil then Continue;

    DS := TDataSet(ListDatasets.Items.Objects[I]);
    QConf.QueryComponentName := ListDatasets.Items[I];
    QConf.DataSourceName     := TFEQueryInspector.FindDataSourceName(FRoot, DS);
    QConf.TabCaption         := FModel.NewTabCaption(DS.Name, ListDatasets.Items[I]);
    QConf.Fields             := TFEQueryInspector.ReadFieldMappings(DS, FModel.Mode);

    O := FindOld(QConf);
    if O >= 0 then
    begin
      Used[O] := True;
      { Without a caption of its own the tab has the name of the dataset. }
      if not AnsiEndsText('.' + Old[O].TabCaption,
           '.' + Old[O].QueryComponentName) then
        QConf.TabCaption := Old[O].TabCaption;
      for F := 0 to High(QConf.Fields) do
      begin
        OF_ := FindField(Old[O], QConf.Fields[F].FieldName);
        if OF_ < 0 then Continue;
        { The type always comes from the dataset; if it changed, the old
          component and rules no longer make sense. }
        Kind := QConf.Fields[F].FieldKind;
        if Old[O].Fields[OF_].FieldKind = Kind then
          QConf.Fields[F] := Old[O].Fields[OF_];
      end;
    end;
    FModel.AddQuery(QConf);
  end;
end;

function TFEStepQuery.Validate: Boolean;
var
  I: Integer;
  AnyChecked: Boolean;
  Empty: string;
begin
  Result := False;
  AnyChecked := False;
  for I := 0 to ListDatasets.Count - 1 do
    if ListDatasets.Checked[I] and (ListDatasets.Items.Objects[I] <> nil) then
      AnyChecked := True;
  if not AnyChecked then
  begin
    MessageDlg('FormExpert', 'Selecione ao menos um dataset.', mtWarning, [mbOK], 0);
    Exit;
  end;

  SaveToModel;
  Empty := '';
  for I := 0 to FModel.QueryCount - 1 do
    if Length(FModel.GetQuery(I).Fields) = 0 then
      Empty := Empty + LineEnding + '  ' + FModel.GetQuery(I).QueryComponentName;
  if Empty <> '' then
  begin
    MessageDlg('FormExpert', 'Não foi possível ler os campos de:' + Empty + LineEnding +
      LineEnding + 'Crie os campos no editor de campos do dataset ou conecte ' +
      'o banco em tempo de projeto.', mtWarning, [mbOK], 0);
    Exit;
  end;
  Result := True;
end;

end.
