unit FE_QueryInspector;

{$mode objfpc}{$H+}

interface

uses
  Classes, DB, FE_Types;

type
  { Reads TSQLQuery (and any TDataSet descendant) components from a TComponent
    root, typically the LookupRoot of the active form designer, and from the
    data modules open in the IDE.

    A component is identified by its path as seen from the form: "SQLQuery1"
    on the form itself, "DataModule1.SQLQuery1" elsewhere. }
  TFEQueryInspector = class
  public
    { Returns the paths, where Objects[i] = TDataSet instance.
      Caller owns the returned list. ADataModules may be nil. }
    class function FindDatasets(ARoot: TComponent;
      ADataModules: TFPList = nil): TStringList;

    class function ComponentPath(ARoot, AComp: TComponent): string;
    { The component with that path, or nil. }
    class function FindByPath(ARoot: TComponent; ADataModules: TFPList;
      const APath: string): TComponent;

    { Reads FieldDefs from ADataset and returns a TFEFieldMappings array.
      Calls FieldDefs.Update if the dataset is not active. }
    class function ReadFieldMappings(ADataset: TDataSet;
      AMode: TFEComponentMode): TFEFieldMappings;

    { Returns the path of the TDataSource linked to ADataset, in ARoot or else
      next to the dataset, or an empty string if none is found. }
    class function FindDataSourceName(ARoot: TComponent;
      ADataset: TDataSet): string;
  end;

implementation

uses
  SysUtils, FE_FieldMapper;

class function TFEQueryInspector.FindDatasets(ARoot: TComponent;
  ADataModules: TFPList): TStringList;

  procedure AddFrom(AOwner: TComponent);
  var
    I: Integer;
  begin
    for I := 0 to AOwner.ComponentCount - 1 do
      if AOwner.Components[I] is TDataSet then
        Result.AddObject(ComponentPath(ARoot, AOwner.Components[I]),
          AOwner.Components[I]);
  end;

var
  M: Integer;
begin
  Result := TStringList.Create;
  if ARoot = nil then Exit;
  AddFrom(ARoot);
  if ADataModules <> nil then
    for M := 0 to ADataModules.Count - 1 do
      AddFrom(TComponent(ADataModules[M]));
end;

class function TFEQueryInspector.ComponentPath(ARoot, AComp: TComponent): string;
begin
  Result := AComp.Name;
  if (AComp.Owner <> nil) and (AComp.Owner <> ARoot) then
    Result := AComp.Owner.Name + '.' + Result;
end;

class function TFEQueryInspector.FindByPath(ARoot: TComponent;
  ADataModules: TFPList; const APath: string): TComponent;
var
  P, M: Integer;
  Module: TComponent;
begin
  P := Pos('.', APath);
  if P = 0 then Exit(ARoot.FindComponent(APath));
  Result := nil;
  if ADataModules = nil then Exit;
  for M := 0 to ADataModules.Count - 1 do
  begin
    Module := TComponent(ADataModules[M]);
    if SameText(Module.Name, Copy(APath, 1, P - 1)) then
      Exit(Module.FindComponent(Copy(APath, P + 1, MaxInt)));
  end;
end;

class function TFEQueryInspector.ReadFieldMappings(ADataset: TDataSet;
  AMode: TFEComponentMode): TFEFieldMappings;
var
  I: Integer;
  Suggested: string;

  procedure FillFromField(AIdx: Integer; const AName: string;
    AKind: TFEFieldKind; ARequired: Boolean; AMaxLen: Integer);
  begin
    Suggested := TFEFieldMapper.KindToComponentClass(AKind, AMode);
    Result[AIdx].FieldName             := AName;
    Result[AIdx].FieldKind             := AKind;
    Result[AIdx].SuggestedClass        := Suggested;
    Result[AIdx].ComponentClass        := Suggested;
    Result[AIdx].UserOverridden        := False;
    Result[AIdx].LabelCaption          := TFEFieldMapper.SuggestCaption(AName);
    Result[AIdx].Hint                  := '';
    Result[AIdx].TabName               := '';
    Result[AIdx].GroupName             := '';
    Result[AIdx].ColumnIndex           := 0;
    Result[AIdx].Width                 := FE_CTRL_W;
    Result[AIdx].Height                := FE_CTRL_H;
    Result[AIdx].ExistingComponentName := '';
    Result[AIdx].GeneratedName         := '';
    Result[AIdx].Rebinds               := False;
    Result[AIdx].AreaIndex             := 0;
    { The database fills auto-increment values, so never demand them. }
    Result[AIdx].ValidationRule.Required  := ARequired and (AKind <> fkAutoInc);
    Result[AIdx].ValidationRule.HasMin    := False;
    Result[AIdx].ValidationRule.HasMax    := False;
    Result[AIdx].ValidationRule.MinValue  := 0;
    Result[AIdx].ValidationRule.MaxValue  := 0;
    Result[AIdx].ValidationRule.MinLength := 0;
    { Size only means "characters" for text; it is the scale of BCD fields. }
    if AKind = fkString then
      Result[AIdx].ValidationRule.MaxLength := AMaxLen
    else
      Result[AIdx].ValidationRule.MaxLength := 0;
  end;

begin
  Result := nil;

  { Priority 1: persistent fields created via the FieldEditor (always
    available at design-time, even without an active connection). }
  if ADataset.Fields.Count > 0 then
  begin
    SetLength(Result, ADataset.Fields.Count);
    for I := 0 to ADataset.Fields.Count - 1 do
      FillFromField(I,
        ADataset.Fields[I].FieldName,
        TFEFieldMapper.FieldToKind(ADataset.Fields[I]),
        ADataset.Fields[I].Required,
        ADataset.Fields[I].Size);
    Exit;
  end;

  { Priority 2: FieldDefs — populated when the dataset was prepared or
    when FieldDefs.Update is called with an active connection. }
  try
    if ADataset.FieldDefs.Count = 0 then
      ADataset.FieldDefs.Update;
  except
    Exit; // no connection available — return empty
  end;

  if ADataset.FieldDefs.Count = 0 then Exit;

  SetLength(Result, ADataset.FieldDefs.Count);
  for I := 0 to ADataset.FieldDefs.Count - 1 do
    FillFromField(I,
      ADataset.FieldDefs[I].Name,
      TFEFieldMapper.FieldDefToKind(ADataset.FieldDefs[I]),
      ADataset.FieldDefs[I].Required,
      ADataset.FieldDefs[I].Size);
end;

class function TFEQueryInspector.FindDataSourceName(ARoot: TComponent;
  ADataset: TDataSet): string;

  function FindIn(AOwner: TComponent): string;
  var
    I: Integer;
  begin
    Result := '';
    if AOwner = nil then Exit;
    for I := 0 to AOwner.ComponentCount - 1 do
      if (AOwner.Components[I] is TDataSource) and
         (TDataSource(AOwner.Components[I]).DataSet = ADataset) then
        Exit(ComponentPath(ARoot, AOwner.Components[I]));
  end;

begin
  Result := FindIn(ARoot);
  if (Result = '') and (ADataset.Owner <> ARoot) then
    Result := FindIn(ADataset.Owner);
end;

end.
