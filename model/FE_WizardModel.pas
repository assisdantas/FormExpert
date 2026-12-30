unit FE_WizardModel;

{$mode objfpc}{$H+}

interface

uses
  Classes, FE_Types, FE_SuggestionRules;

type
  TFEWizardModel = class
  private
    FQueries: TFEQueryConfigs;
  public
    Mode:                    TFEComponentMode;
    LayoutMode:              TFELayoutMode;
    ColumnCount:             Integer;
    UseScrollBox:            Boolean;
    UsePageControl:          Boolean;
    { Controls as wide as their content needs, up to the column. }
    ProportionalWidth:       Boolean;
    GenerateEventStubs:      Boolean;
    GenerateValidation:      Boolean;
    ExportJsonAfterGenerate: Boolean;
    { True after a JSON import: Step 2 may then apply the imported field
      settings to a dataset with another name. }
    Imported:                Boolean;
    { Where the user wants the fields: a component name, FE_TARGET_FORM or '' for
      the automatic choice. }
    TargetContainer:         string;
    { Filled by TFETargetFinder.Assign. }
    Areas:                   array of TFETargetArea;
    { Filled by TFEFormDiff.Compare; the user selects what to apply. }
    Changes:                 TFEFormChanges;
    { The selected area: free part of its container, in 96-dpi pixels. }
    CurrentArea:             Integer;
    TargetLeft:              Integer;
    TargetTop:               Integer;
    TargetWidth:             Integer;
    TargetHeight:            Integer;
    TargetFormClassName:     string;
    TargetUnitFile:          string;
    { Data modules open in the IDE; their datasets can be used too, as
      "DataModule1.SQLQuery1". Not owned. }
    DataModules:             TFPList;
    { Which field each generated control stands for, kept in the project:
      "EditNOME=SQLQuery1/NOME". Controls that are not data-aware have nothing
      else that tells. }
    ControlOwners:           TStringList;
    { Of the user, for every project; see FE_SuggestionRules. }
    Rules:                   TFESuggestionRules;
    RulesFile:               string;
    PresetFolder:            string;   // see FE_Presets

    constructor Create;
    destructor Destroy; override;

    procedure AddQuery(const AConfig: TFEQueryConfig);
    procedure ClearQueries;
    function  QueryCount: Integer;
    function  GetQuery(AIndex: Integer): TFEQueryConfig;
    procedure SetQuery(AIndex: Integer; const AConfig: TFEQueryConfig);
    function  IndexOfQuery(const AName: string): Integer;
    { AName, or APath if a query already has that caption: equal captions would
      put both datasets on one tab. }
    function  NewTabCaption(const AName, APath: string): string;
    function  TotalFieldCount: Integer;
    { Fields the user wants, in one query or in all of them. }
    function  WantedCount(AQuery: Integer): Integer;
    function  TotalWantedCount: Integer;
    { Swaps the field with its neighbour (ADelta = -1 or 1) in the same query.
      False at either end. }
    function  MoveField(AQuery, AField, ADelta: Integer): Boolean;

    { Makes BuildPlan plan the fields of that area. }
    procedure SelectArea(AIndex: Integer);
    { Takes over everything that is part of a saved configuration. }
    procedure AssignConfig(ASource: TFEWizardModel);
    { The parts of it that do not depend on the form. }
    procedure AssignOptions(ASource: TFEWizardModel);
    procedure AssignQueries(ASource: TFEWizardModel);

    { Rebuild SuggestedClass for every field when mode changes,
      preserving manual overrides (UserOverridden = True). }
    procedure RefreshSuggestions;
  end;

implementation

uses
  SysUtils, FE_FieldMapper;

constructor TFEWizardModel.Create;
begin
  inherited Create;
  Mode                    := cmDataAware;
  LayoutMode              := lmColumns;
  ColumnCount             := 2;
  UseScrollBox            := True;
  UsePageControl          := False;
  ProportionalWidth       := True;
  GenerateEventStubs      := False;
  GenerateValidation      := True;
  ExportJsonAfterGenerate := False;
  Imported                := False;
  TargetWidth             := 560;
  TargetHeight            := 400;
  DataModules             := TFPList.Create;
  ControlOwners           := TStringList.Create;
  SetLength(FQueries, 0);
end;

destructor TFEWizardModel.Destroy;
begin
  ControlOwners.Free;
  DataModules.Free;
  inherited Destroy;
end;

procedure TFEWizardModel.AddQuery(const AConfig: TFEQueryConfig);
var
  N: Integer;
begin
  N := Length(FQueries);
  SetLength(FQueries, N + 1);
  FQueries[N] := AConfig;
end;

procedure TFEWizardModel.ClearQueries;
begin
  SetLength(FQueries, 0);
end;

function TFEWizardModel.QueryCount: Integer;
begin
  Result := Length(FQueries);
end;

function TFEWizardModel.GetQuery(AIndex: Integer): TFEQueryConfig;
begin
  Result := FQueries[AIndex];
end;

procedure TFEWizardModel.SetQuery(AIndex: Integer; const AConfig: TFEQueryConfig);
begin
  FQueries[AIndex] := AConfig;
end;

function TFEWizardModel.IndexOfQuery(const AName: string): Integer;
begin
  Result := High(FQueries);
  while (Result >= 0) and
        not SameText(FQueries[Result].QueryComponentName, AName) do
    Dec(Result);
end;

function TFEWizardModel.NewTabCaption(const AName, APath: string): string;
var
  I: Integer;
begin
  Result := AName;
  for I := 0 to High(FQueries) do
    if SameText(FQueries[I].TabCaption, AName) then Exit(APath);
end;

function TFEWizardModel.TotalFieldCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(FQueries) do
    Inc(Result, Length(FQueries[I].Fields));
end;

function TFEWizardModel.WantedCount(AQuery: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(FQueries[AQuery].Fields) do
    if not FQueries[AQuery].Fields[I].Excluded then Inc(Result);
end;

function TFEWizardModel.TotalWantedCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(FQueries) do
    Inc(Result, WantedCount(I));
end;

function TFEWizardModel.MoveField(AQuery, AField, ADelta: Integer): Boolean;
var
  Fields: TFEFieldMappings;
  Moved: TFEFieldMapping;
begin
  Result := (AField + ADelta >= 0) and
    (AField + ADelta <= High(FQueries[AQuery].Fields));
  if not Result then Exit;
  { A copy: GetQuery hands out the same array. }
  Fields := Copy(FQueries[AQuery].Fields);
  Moved  := Fields[AField];
  Fields[AField] := Fields[AField + ADelta];
  Fields[AField + ADelta] := Moved;
  FQueries[AQuery].Fields := Fields;
end;

procedure TFEWizardModel.SelectArea(AIndex: Integer);
begin
  CurrentArea  := AIndex;
  TargetLeft   := Areas[AIndex].Left;
  TargetTop    := Areas[AIndex].Top;
  TargetWidth  := Areas[AIndex].Width;
  TargetHeight := Areas[AIndex].Height;
end;

procedure TFEWizardModel.AssignConfig(ASource: TFEWizardModel);
begin
  TargetContainer := ASource.TargetContainer;
  AssignOptions(ASource);
  AssignQueries(ASource);
end;

procedure TFEWizardModel.AssignOptions(ASource: TFEWizardModel);
begin
  Mode                    := ASource.Mode;
  LayoutMode              := ASource.LayoutMode;
  ColumnCount             := ASource.ColumnCount;
  UseScrollBox            := ASource.UseScrollBox;
  UsePageControl          := ASource.UsePageControl;
  ProportionalWidth       := ASource.ProportionalWidth;
  GenerateEventStubs      := ASource.GenerateEventStubs;
  GenerateValidation      := ASource.GenerateValidation;
  ExportJsonAfterGenerate := ASource.ExportJsonAfterGenerate;
end;

procedure TFEWizardModel.AssignQueries(ASource: TFEWizardModel);
begin
  FQueries := Copy(ASource.FQueries);
  Imported := True;
end;

procedure TFEWizardModel.RefreshSuggestions;
var
  QI, FI, R: Integer;
  Suggested: string;
begin
  for QI := 0 to High(FQueries) do
    for FI := 0 to High(FQueries[QI].Fields) do
      with FQueries[QI].Fields[FI] do
      begin
        Suggested       := TFEFieldMapper.DefaultClass(FQueries[QI].Fields[FI], Mode);
        SuggestedValues := '';
        R := TFERuleBook.Find(Rules, FQueries[QI].Fields[FI], Mode);
        if R >= 0 then
        begin
          SuggestedValues := Rules[R].CheckValues;
          if Mode = cmDataAware then
            Suggested := Rules[R].DataAwareClass
          else
            Suggested := Rules[R].StandardClass;
        end;
        SuggestedClass := Suggested;
        if not UserOverridden then
          ComponentClass := Suggested
        else
        begin
          ComponentClass := TFEFieldMapper.AdaptClassToMode(ComponentClass,
            FieldKind, Mode);
          UserOverridden := ComponentClass <> Suggested;
        end;
      end;
end;

end.
