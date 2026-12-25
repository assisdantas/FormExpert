unit FE_QueryInspector;

{$mode objfpc}{$H+}

interface

uses
  Classes, DB, FE_Types;

type
  { Reads TSQLQuery (and any TDataSet descendant) components from a TComponent
    root, typically the LookupRoot of the active form designer. }
  TFEQueryInspector = class
  public
    { Returns a TStringList where Objects[i] = TDataSet instance.
      Caller owns the returned list. }
    class function FindDatasets(ARoot: TComponent): TStringList;

    { Reads FieldDefs from ADataset and returns a TFEFieldMappings array.
      Calls FieldDefs.Update if the dataset is not active. }
    class function ReadFieldMappings(ADataset: TDataSet;
      AMode: TFEComponentMode): TFEFieldMappings;

    { Returns the name of the TDataSource linked to ADataset in ARoot,
      or an empty string if none is found. }
    class function FindDataSourceName(ARoot: TComponent;
      ADataset: TDataSet): string;
  end;

implementation

uses
  SysUtils, FE_FieldMapper;

class function TFEQueryInspector.FindDatasets(ARoot: TComponent): TStringList;
var
  I: Integer;
  C: TComponent;
begin
  Result := TStringList.Create;
  if ARoot = nil then Exit;
  for I := 0 to ARoot.ComponentCount - 1 do
  begin
    C := ARoot.Components[I];
    if C is TDataSet then
      Result.AddObject(C.Name, C);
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
var
  I:  Integer;
  C:  TComponent;
  DS: TDataSource;
begin
  Result := '';
  if ARoot = nil then Exit;
  for I := 0 to ARoot.ComponentCount - 1 do
  begin
    C := ARoot.Components[I];
    if C is TDataSource then
    begin
      DS := TDataSource(C);
      if DS.DataSet = ADataset then
      begin
        Result := C.Name;
        Exit;
      end;
    end;
  end;
end;

end.
