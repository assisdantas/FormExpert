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
    FModel:    TFEWizardModel;
    FDatasets: TStringList;   // Objects[i] = TDataSet instance

    procedure BuildList(ARoot: TComponent);
  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;

    { Call once after Create to bind the model and populate the dataset list. }
    procedure Init(AModel: TFEWizardModel; AFormRoot: TComponent);
    procedure LoadFromModel;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

implementation

{$R *.lfm}

uses
  Dialogs, FE_QueryInspector;

constructor TFEStepQuery.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDatasets := TStringList.Create;
end;

destructor TFEStepQuery.Destroy;
begin
  FDatasets.Free;
  inherited;
end;

procedure TFEStepQuery.Init(AModel: TFEWizardModel; AFormRoot: TComponent);
begin
  FModel := AModel;
  BuildList(AFormRoot);
  LoadFromModel;
end;

procedure TFEStepQuery.BuildList(ARoot: TComponent);
var
  Found: TStringList;
  I: Integer;
begin
  ListDatasets.Clear;
  FDatasets.Clear;

  Found := TFEQueryInspector.FindDatasets(ARoot);
  try
    for I := 0 to Found.Count - 1 do
    begin
      ListDatasets.Items.AddObject(Found[I], Found.Objects[I]);
      FDatasets.AddObject(Found[I], Found.Objects[I]);
    end;
  finally
    Found.Free;
  end;

  if ListDatasets.Count = 0 then
    ListDatasets.Items.Add('(nenhum TDataSet encontrado no formulário)');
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

procedure TFEStepQuery.SaveToModel;
var
  I: Integer;
  DS: TDataSet;
  QConf: TFEQueryConfig;
begin
  FModel.ClearQueries;
  for I := 0 to ListDatasets.Count - 1 do
  begin
    if not ListDatasets.Checked[I] then Continue;
    if ListDatasets.Items.Objects[I] = nil then Continue;

    DS := TDataSet(ListDatasets.Items.Objects[I]);
    QConf.QueryComponentName := ListDatasets.Items[I];
    QConf.DataSourceName     := TFEQueryInspector.FindDataSourceName(DS.Owner, DS);
    QConf.TabCaption         := ListDatasets.Items[I];
    QConf.Fields             := TFEQueryInspector.ReadFieldMappings(DS, FModel.Mode);
    FModel.AddQuery(QConf);
  end;
end;

function TFEStepQuery.Validate: Boolean;
var
  I: Integer;
begin
  for I := 0 to ListDatasets.Count - 1 do
    if ListDatasets.Checked[I] then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
  ShowMessage('Selecione ao menos um dataset.');
end;

end.
