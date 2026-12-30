unit FE_ValidationBuilder;

{$mode objfpc}{$H+}

{ Turns the validation rules of one dataset into the source of a method
    function TForm1.ValidarSQLQuery1: Boolean;
  that shows a message and returns False at the first broken rule. }

interface

uses
  FE_Types;

type
  TFEValidationBuilder = class
  public
    class function MethodName(const AQConf: TFEQueryConfig): string;

    { False for fields that are not generated, that the user cannot edit or that
      the database fills. }
    class function CanValidate(const AMapping: TFEFieldMapping): Boolean;

    { Why the rules of the field are not, or not all, checked by the method; ''
      if they are. For the user. }
    class function RuleNote(const AMapping: TFEFieldMapping;
      AMode: TFEComponentMode): string;

    { Whole method, or '' when no field has a rule that can be checked.
      In standard mode the GeneratedName of the fields must be filled. }
    class function BuildMethod(const AFormClass: string;
      const AQConf: TFEQueryConfig; AMode: TFEComponentMode): string;
  end;

implementation

uses
  SysUtils, StrUtils;

function FloatLiteral(const AValue: Extended): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator  := '.';
  FS.ThousandSeparator := #0;
  Result := FloatToStr(AValue, FS);
end;

class function TFEValidationBuilder.MethodName(
  const AQConf: TFEQueryConfig): string;
begin
  { The dataset may be in a data module: "DataModule1.SQLQuery1". }
  Result := 'Validar' + StringReplace(AQConf.QueryComponentName, '.', '_', []);
end;

class function TFEValidationBuilder.CanValidate(
  const AMapping: TFEFieldMapping): Boolean;
begin
  Result := not AMapping.Excluded and not AMapping.ReadOnly and
    (AMapping.FieldKind <> fkAutoInc) and (AMapping.Source.Origin = foData);
end;

class function TFEValidationBuilder.RuleNote(const AMapping: TFEFieldMapping;
  AMode: TFEComponentMode): string;
var
  HasLimits: Boolean;
begin
  Result := '';
  { The value of the field is checked, whatever the control is. }
  if AMode = cmDataAware then Exit;
  with AMapping.ValidationRule do
  begin
    HasLimits := HasMin or HasMax or (MinLength > 0) or (MaxLength > 0);
    if not Required and not HasLimits then Exit;
    if AnsiMatchText(AMapping.ComponentClass, ['TEdit', 'TMemo', 'TComboBox']) then
      Exit;
    if AnsiMatchText(AMapping.ComponentClass, ['TSpinEdit', 'TFloatSpinEdit',
         'TCheckBox']) then
    begin
      if Required then
        Result := Format('Um %s sempre tem um valor, por isso "Obrigatório" não ' +
          'gera nenhuma verificação.', [AMapping.ComponentClass]);
    end
    else if not AnsiMatchText(AMapping.ComponentClass, ['TDateTimePicker',
         'TRadioGroup', 'TImage']) then
      Result := Format('O FormExpert não sabe ler o valor de um %s. As regras ' +
        'deste campo não entram na função de validação.', [AMapping.ComponentClass]);
  end;
end;

class function TFEValidationBuilder.BuildMethod(const AFormClass: string;
  const AQConf: TFEQueryConfig; AMode: TFEComponentMode): string;
var
  Body: string;
  NeedsVar: Boolean;

  procedure AddCheck(const ACondition, AMessage: string);
  begin
    Body := Body +
      '  if ' + ACondition + ' then' + LineEnding +
      '  begin' + LineEnding +
      '    MessageDlg(' + QuotedStr(AMessage) + ', mtWarning, [mbOK], 0);' + LineEnding +
      '    Exit;' + LineEnding +
      '  end;' + LineEnding;
  end;

  { "(V < 1) or (V > 10)", or '' without limits. }
  function RangeCondition(const V: string; const R: TFEValidationRule): string;
  begin
    Result := '';
    if R.HasMin then
      Result := '(' + V + ' < ' + FloatLiteral(R.MinValue) + ')';
    if R.HasMax then
      Result := Result + IfThen(Result <> '', ' or ', '') +
        '(' + V + ' > ' + FloatLiteral(R.MaxValue) + ')';
  end;

  function RangeMessage(const ACaption: string; const R: TFEValidationRule): string;
  begin
    if R.HasMin and R.HasMax then
      Result := Format('O campo "%s" deve estar entre %s e %s.',
        [ACaption, FloatToStr(R.MinValue), FloatToStr(R.MaxValue)])
    else if R.HasMin then
      Result := Format('O campo "%s" deve ser no mínimo %s.',
        [ACaption, FloatToStr(R.MinValue)])
    else
      Result := Format('O campo "%s" deve ser no máximo %s.',
        [ACaption, FloatToStr(R.MaxValue)]);
  end;

  procedure AddLengthChecks(const AText, ACaption: string;
    const R: TFEValidationRule);
  var
    Len: string;
  begin
    { Count characters, not UTF-8 bytes. }
    Len := 'Length(UTF8Decode(' + AText + '))';
    if R.MinLength > 0 then
      AddCheck('(' + AText + ' <> '''') and (' + Len + ' < ' +
        IntToStr(R.MinLength) + ')',
        Format('O campo "%s" deve ter no mínimo %d caracteres.',
          [ACaption, R.MinLength]));
    if R.MaxLength > 0 then
      AddCheck(Len + ' > ' + IntToStr(R.MaxLength),
        Format('O campo "%s" deve ter no máximo %d caracteres.',
          [ACaption, R.MaxLength]));
  end;

  procedure AddDataAware(const FM: TFEFieldMapping; const ACaption: string);
  var
    Range, Before: string;
  const
    { A variable keeps the lines short; CodeTools breaks long ones, even in the
      middle of a string. }
    F = 'Campo';
  begin
    Before := Body;
    Body   := '';
    if FM.ValidationRule.Required then
      AddCheck(F + '.IsNull' + IfThen(FM.FieldKind in [fkString, fkMemo],
        ' or (Trim(' + F + '.AsString) = '''')', ''),
        Format('Preencha o campo "%s".', [ACaption]));
    if FM.FieldKind in [fkString, fkMemo] then
      AddLengthChecks(F + '.AsString', ACaption, FM.ValidationRule);
    if FM.FieldKind in FE_NUMBER_KINDS then
    begin
      Range := RangeCondition(F + '.AsFloat', FM.ValidationRule);
      if Range <> '' then
        AddCheck('not ' + F + '.IsNull and (' + Range + ')',
          RangeMessage(ACaption, FM.ValidationRule));
    end;
    if Body <> '' then
      Body := '  Campo := ' + AQConf.QueryComponentName + '.FieldByName(' +
        QuotedStr(FM.FieldName) + ');' + LineEnding + Body;
    Body := Before + Body;
  end;

  procedure AddStandard(const FM: TFEFieldMapping; const ACaption: string);
  var
    C, Range: string;
  begin
    C := FM.GeneratedName;
    if C = '' then Exit;
    if AnsiMatchText(FM.ComponentClass, ['TEdit', 'TMemo', 'TComboBox']) then
    begin
      if FM.ValidationRule.Required then
        AddCheck('Trim(' + C + '.Text) = ''''',
          Format('Preencha o campo "%s".', [ACaption]));
      if FM.FieldKind in FE_NUMBER_KINDS then
      begin
        Range := RangeCondition('Valor', FM.ValidationRule);
        if Range <> '' then
        begin
          NeedsVar := True;
          AddCheck('(Trim(' + C + '.Text) <> '''') and (not TryStrToFloat(Trim(' +
            C + '.Text), Valor) or ' + Range + ')',
            RangeMessage(ACaption, FM.ValidationRule));
        end;
      end
      else if FM.FieldKind in [fkString, fkMemo] then
        AddLengthChecks(C + '.Text', ACaption, FM.ValidationRule);
    end
    else if AnsiMatchText(FM.ComponentClass, ['TSpinEdit', 'TFloatSpinEdit']) then
    begin
      Range := RangeCondition(C + '.Value', FM.ValidationRule);
      if Range <> '' then
        AddCheck(Range, RangeMessage(ACaption, FM.ValidationRule));
    end
    else if FM.ValidationRule.Required then
    begin
      if SameText(FM.ComponentClass, 'TDateTimePicker') then
        AddCheck(C + '.DateIsNull', Format('Preencha o campo "%s".', [ACaption]))
      else if SameText(FM.ComponentClass, 'TRadioGroup') then
        AddCheck(C + '.ItemIndex < 0', Format('Preencha o campo "%s".', [ACaption]))
      else if SameText(FM.ComponentClass, 'TImage') then
        AddCheck(C + '.Picture.Graphic = nil',
          Format('Preencha o campo "%s".', [ACaption]));
    end;
  end;

var
  I: Integer;
  Caption: string;
begin
  Body     := '';
  NeedsVar := False;
  for I := 0 to High(AQConf.Fields) do
  begin
    if not CanValidate(AQConf.Fields[I]) then Continue;
    Caption := AQConf.Fields[I].LabelCaption;
    if Caption = '' then Caption := AQConf.Fields[I].FieldName;
    if AMode = cmDataAware then
      AddDataAware(AQConf.Fields[I], Caption)
    else
      AddStandard(AQConf.Fields[I], Caption);
  end;
  if Body = '' then Exit('');

  Result := 'function ' + AFormClass + '.' + MethodName(AQConf) + ': Boolean;' +
    LineEnding;
  if AMode = cmDataAware then
    Result := Result + 'var' + LineEnding + '  Campo: TField;' + LineEnding
  else if NeedsVar then
    Result := Result + 'var' + LineEnding + '  Valor: Double;' + LineEnding;
  Result := Result + 'begin' + LineEnding +
    '  Result := False;' + LineEnding + Body +
    '  Result := True;' + LineEnding + 'end;';
end;

end.
