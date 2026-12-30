unit FE_JsonSerializer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, FE_Types, FE_WizardModel;

type
  TFEJsonSerializer = class
  public
    { Serialises the model to a JSON string. }
    class function ModelToJson(AModel: TFEWizardModel): string;

    { Deserialises JSON back into AModel, overwriting its contents.
      Raises EFEJsonError on malformed input and then leaves AModel as it was. }
    class procedure JsonToModel(const AJson: string; AModel: TFEWizardModel);

    { Convenience wrappers for file I/O. }
    class procedure SaveToFile(AModel: TFEWizardModel; const AFileName: string);
    class procedure LoadFromFile(AModel: TFEWizardModel; const AFileName: string);
  end;

  EFEJsonError = class(Exception);

implementation

uses
  Math, StrUtils, fpjson, jsonparser, FE_FieldMapper;

{ ---- helpers ---- }

function LayoutModeToStr(M: TFELayoutMode): string;
begin
  case M of
    lmColumns: Result := 'columns';
    lmTabs:    Result := 'tabs';
    lmGroups:  Result := 'groups';
  else
    Result := 'columns';
  end;
end;

function StrToLayoutMode(const S: string): TFELayoutMode;
begin
  if S = 'tabs'   then Result := lmTabs
  else if S = 'groups' then Result := lmGroups
  else                      Result := lmColumns;
end;

function SerialiseValidation(const R: TFEValidationRule): TJSONObject;
begin
  Result := TJSONObject.Create([
    'required',   R.Required,
    'minLength',  R.MinLength,
    'maxLength',  R.MaxLength
  ]);
  { An absent limit means "no limit". }
  if R.HasMin then Result.Add('minValue', Double(R.MinValue));
  if R.HasMax then Result.Add('maxValue', Double(R.MaxValue));
end;

function SerialiseMapping(const M: TFEFieldMapping): TJSONObject;
var
  Stubs: TJSONArray;
  Source: TJSONObject;
  I: Integer;
begin
  Stubs := TJSONArray.Create;
  for I := 0 to High(M.EventStubs) do
    Stubs.Add(M.EventStubs[I]);

  Result := TJSONObject.Create([
    'fieldName',      M.FieldName,
    'fieldKind',      TFEFieldMapper.KindId(M.FieldKind),
    'suggestedClass', M.SuggestedClass,
    'componentClass', M.ComponentClass,
    'userOverridden', M.UserOverridden,
    'labelCaption',   M.LabelCaption,
    'hint',           M.Hint,
    'tabName',        M.TabName,
    'groupName',      M.GroupName,
    'columnIndex',    M.ColumnIndex,
    'width',          M.Width,
    'height',         M.Height,
    'eventStubs',     Stubs,
    'include',        not M.Excluded,
    'readOnly',       M.ReadOnly,
    'validation',     SerialiseValidation(M.ValidationRule)
  ]);
  if M.HasDecimals then
    Result.Add('decimals', M.Decimals);
  if M.CheckValues <> '' then
    Result.Add('checkValues', M.CheckValues);
  if M.LookupDataset <> '' then
    Result.Add('lookup', TJSONObject.Create([
      'dataset', M.LookupDataset,
      'key',     M.LookupKey,
      'display', M.LookupDisplay
    ]));
  if M.Source.Known then
  begin
    Source := TJSONObject.Create([
      'caption',   M.Source.Caption,
      'hidden',    M.Source.Hidden,
      'readOnly',  M.Source.ReadOnly,
      'required',  M.Source.Required,
      'maxLength', M.Source.MaxLength
    ]);
    Result.Add('source', Source);
  end;
end;

function SerialiseQuery(const Q: TFEQueryConfig): TJSONObject;
var
  Fields: TJSONArray;
  I: Integer;
begin
  Fields := TJSONArray.Create;
  for I := 0 to High(Q.Fields) do
    Fields.Add(SerialiseMapping(Q.Fields[I]));

  Result := TJSONObject.Create([
    'queryComponentName', Q.QueryComponentName,
    'dataSourceName',     Q.DataSourceName,
    'tabCaption',         Q.TabCaption,
    'fields',             Fields
  ]);
end;

{ ---- TFEJsonSerializer ---- }

class function TFEJsonSerializer.ModelToJson(AModel: TFEWizardModel): string;
var
  Root: TJSONObject;
  QArr: TJSONArray;
  I: Integer;
begin
  QArr := TJSONArray.Create;
  for I := 0 to AModel.QueryCount - 1 do
    QArr.Add(SerialiseQuery(AModel.GetQuery(I)));

  Root := TJSONObject.Create([
    'mode',                    IfThen(AModel.Mode = cmDataAware, 'dataAware', 'standard'),
    'layoutMode',              LayoutModeToStr(AModel.LayoutMode),
    'columnCount',             AModel.ColumnCount,
    'targetContainer',         AModel.TargetContainer,
    'useScrollBox',            AModel.UseScrollBox,
    'usePageControl',          AModel.UsePageControl,
    'proportionalWidth',       AModel.ProportionalWidth,
    'generateEventStubs',      AModel.GenerateEventStubs,
    'generateValidation',      AModel.GenerateValidation,
    'exportJsonAfterGenerate', AModel.ExportJsonAfterGenerate,
    'queries',                 QArr
  ]);
  try
    Result := Root.FormatJSON;
  finally
    Root.Free;
  end;
end;

procedure ReadConfig(Root: TJSONObject; AModel: TFEWizardModel);
var
  QObj, FObj, VObj, SObj, LObj: TJSONObject;
  QArr, FArr, StArr: TJSONArray;
  QConf: TFEQueryConfig;
  FM: TFEFieldMapping;
  I, J, K: Integer;
begin
  if Root.Get('mode', 'dataAware') = 'dataAware' then
    AModel.Mode := cmDataAware
  else
    AModel.Mode := cmStandard;
  AModel.LayoutMode              := StrToLayoutMode(Root.Get('layoutMode', 'columns'));
  AModel.ColumnCount             := 
    EnsureRange(Root.Get('columnCount', 2), 1, FE_MAX_COLUMNS);
  AModel.TargetContainer         := Root.Get('targetContainer', '');
  AModel.UseScrollBox            := Root.Get('useScrollBox', True);
  AModel.UsePageControl          := Root.Get('usePageControl', False);
  { Files of older versions keep the look they were saved with. }
  AModel.ProportionalWidth       := Root.Get('proportionalWidth', False);
  AModel.GenerateEventStubs      := Root.Get('generateEventStubs', False);
  AModel.GenerateValidation      := Root.Get('generateValidation', True);
  AModel.ExportJsonAfterGenerate := Root.Get('exportJsonAfterGenerate', False);

  QArr := TJSONArray(Root.Find('queries', jtArray));
  if QArr <> nil then
    for I := 0 to QArr.Count - 1 do
    begin
      QObj := TJSONObject(QArr.Objects[I]);
      QConf.QueryComponentName := QObj.Get('queryComponentName', '');
      QConf.DataSourceName     := QObj.Get('dataSourceName', '');
      QConf.TabCaption         := QObj.Get('tabCaption', '');

      FArr := TJSONArray(QObj.Find('fields', jtArray));
      if FArr <> nil then
      begin
        SetLength(QConf.Fields, FArr.Count);
        for J := 0 to FArr.Count - 1 do
        begin
          FObj := TJSONObject(FArr.Objects[J]);
          FM   := Default(TFEFieldMapping);
          FM.FieldName             := FObj.Get('fieldName', '');
          FM.FieldKind             := TFEFieldMapper.KindOfId(FObj.Get('fieldKind', 'unknown'));
          FM.SuggestedClass        := FObj.Get('suggestedClass', '');
          FM.ComponentClass        := FObj.Get('componentClass', '');
          FM.UserOverridden        := FObj.Get('userOverridden', False);
          FM.LabelCaption          := FObj.Get('labelCaption', '');
          FM.Hint                  := FObj.Get('hint', '');
          FM.TabName               := FObj.Get('tabName', '');
          FM.GroupName             := FObj.Get('groupName', '');
          FM.ColumnIndex           := FObj.Get('columnIndex', 0);
          FM.Width                 := FObj.Get('width', FE_CTRL_W);
          FM.Height                := FObj.Get('height', FE_CTRL_H);
          FM.ExistingComponentName := '';
          FM.GeneratedName         := '';
          FM.Rebinds               := False;
          FM.AreaIndex             := 0;

          FM.Excluded := not FObj.Get('include', True);
          FM.ReadOnly := FObj.Get('readOnly', FM.FieldKind = fkAutoInc);
          FM.HasDecimals := FObj.Find('decimals', jtNumber) <> nil;
          FM.Decimals    := EnsureRange(FObj.Get('decimals', 0), 0, FE_MAX_DECIMALS);
          FM.CheckValues := FObj.Get('checkValues', '');
          LObj := TJSONObject(FObj.Find('lookup', jtObject));
          if LObj <> nil then
          begin
            FM.LookupDataset := LObj.Get('dataset', '');
            FM.LookupKey     := LObj.Get('key', '');
            FM.LookupDisplay := LObj.Get('display', '');
          end;
          { Type, origin and decimals are read from the dataset again. }
          FM.Source := Default(TFEFieldSource);
          FM.Source.Decimals := -1;
          SObj := TJSONObject(FObj.Find('source', jtObject));
          if SObj <> nil then
          begin
            FM.Source.Known     := True;
            FM.Source.Caption   := SObj.Get('caption', '');
            FM.Source.Hidden    := SObj.Get('hidden', False);
            FM.Source.ReadOnly  := SObj.Get('readOnly', False);
            FM.Source.Required  := SObj.Get('required', False);
            FM.Source.MaxLength := SObj.Get('maxLength', 0);
          end;

          StArr := TJSONArray(FObj.Find('eventStubs', jtArray));
          if StArr <> nil then
          begin
            SetLength(FM.EventStubs, StArr.Count);
            for K := 0 to StArr.Count - 1 do
              FM.EventStubs[K] := StArr.Strings[K];
          end else
            SetLength(FM.EventStubs, 0);

          FM.ValidationRule := Default(TFEValidationRule);
          VObj := TJSONObject(FObj.Find('validation', jtObject));
          if VObj <> nil then
          begin
            FM.ValidationRule.Required  := VObj.Get('required',  False);
            FM.ValidationRule.HasMin    := VObj.Find('minValue', jtNumber) <> nil;
            FM.ValidationRule.HasMax    := VObj.Find('maxValue', jtNumber) <> nil;
            FM.ValidationRule.MinValue  := VObj.Get('minValue',  0.0);
            FM.ValidationRule.MaxValue  := VObj.Get('maxValue',  0.0);
            { Files from before the limits were optional stored 0/0 for
              "no limit". }
            if (FM.ValidationRule.MinValue = 0) and
               (FM.ValidationRule.MaxValue = 0) and
               FM.ValidationRule.HasMin and FM.ValidationRule.HasMax then
            begin
              FM.ValidationRule.HasMin := False;
              FM.ValidationRule.HasMax := False;
            end;
            FM.ValidationRule.MinLength := VObj.Get('minLength', 0);
            FM.ValidationRule.MaxLength := VObj.Get('maxLength', 0);
          end;

          QConf.Fields[J] := FM;
        end;
      end else
        SetLength(QConf.Fields, 0);

      AModel.AddQuery(QConf);
    end;
end;

class procedure TFEJsonSerializer.JsonToModel(const AJson: string;
  AModel: TFEWizardModel);
var
  Data: TJSONData;
  Loaded: TFEWizardModel;
begin
  Data := nil;
  try
    Data := GetJSON(AJson);
  except
    on E: Exception do
      raise EFEJsonError.Create('JSON inválido: ' + E.Message);
  end;
  if not (Data is TJSONObject) or
     (TJSONObject(Data).Find('queries', jtArray) = nil) then
  begin
    Data.Free;
    raise EFEJsonError.Create('O arquivo não é uma configuração do FormExpert.');
  end;

  { Read everything before touching AModel, so that a bad file does not cost the
    user the current configuration. }
  Loaded := TFEWizardModel.Create;
  try
    try
      ReadConfig(TJSONObject(Data), Loaded);
    except
      on E: Exception do
        raise EFEJsonError.Create('O arquivo está danificado e não foi importado: ' +
          E.Message);
    end;
    AModel.AssignConfig(Loaded);
    AModel.Imported := True;
  finally
    Loaded.Free;
    Data.Free;
  end;
end;

class procedure TFEJsonSerializer.SaveToFile(AModel: TFEWizardModel;
  const AFileName: string);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Text := ModelToJson(AModel);
    SL.SaveToFile(AFileName);
  finally
    SL.Free;
  end;
end;

class procedure TFEJsonSerializer.LoadFromFile(AModel: TFEWizardModel;
  const AFileName: string);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.LoadFromFile(AFileName);
    JsonToModel(SL.Text, AModel);
  finally
    SL.Free;
  end;
end;

end.
