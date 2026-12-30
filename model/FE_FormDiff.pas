unit FE_FormDiff;

{$mode objfpc}{$H+}

{ Compares the controls already on the form with the fields of the datasets and
  the settings of the wizard. New fields are not listed: they are generated
  anyway. Nothing here changes the form; the generator applies what the user
  selected in step 7. }

interface

uses
  Classes, StdCtrls, FE_Types, FE_WizardModel;

type
  TFEFormDiff = class
  public
    { Fills AModel.Changes. What the user had selected stays selected. }
    class procedure Compare(ARoot: TComponent; AModel: TFEWizardModel);

    { A field that is on the form already starts with the component it has there,
      once and unless the user chose another one. The suggestion stays visible
      next to it. }
    class procedure AdoptClasses(ARoot: TComponent; AModel: TFEWizardModel);

    { The label of the control of that field, or nil. }
    class function LabelOf(ARoot, AControl: TComponent;
      const AFieldName: string): TLabel;

    { The selected changes that delete something, one line each, or ''. }
    class function Deletions(AModel: TFEWizardModel): string;
  end;

implementation

uses
  SysUtils, TypInfo, Controls, DB, Spin, FE_FieldMapper, FE_LayoutEngine,
  FE_QueryInspector, FE_ReuseDetector;

class procedure TFEFormDiff.AdoptClasses(ARoot: TComponent;
  AModel: TFEWizardModel);
var
  QI, FI: Integer;
  QConf: TFEQueryConfig;
begin
  if ARoot = nil then Exit;
  TFEReuseDetector.Detect(ARoot, AModel);
  for QI := 0 to AModel.QueryCount - 1 do
  begin
    QConf := AModel.GetQuery(QI);
    for FI := 0 to High(QConf.Fields) do
      with QConf.Fields[FI] do
      begin
        if (ExistingComponentName = '') or UserOverridden or
           (AdoptedFrom = ExistingComponentName) then Continue;
        AdoptedFrom    := ExistingComponentName;
        ComponentClass := ARoot.FindComponent(ExistingComponentName).ClassName;
        UserOverridden := ComponentClass <> SuggestedClass;
      end;
    AModel.SetQuery(QI, QConf);
  end;
end;

class function TFEFormDiff.LabelOf(ARoot, AControl: TComponent;
  const AFieldName: string): TLabel;
var
  I: Integer;
  C: TComponent;
begin
  for I := 0 to ARoot.ComponentCount - 1 do
    if (ARoot.Components[I] is TLabel) and
       (TLabel(ARoot.Components[I]).FocusControl = AControl) then
      Exit(TLabel(ARoot.Components[I]));
  { The generated label of a control that is not a TWinControl. }
  C := ARoot.FindComponent(TFEReuseDetector.ControlName('TLabel', AFieldName));
  if (C is TLabel) and (TLabel(C).FocusControl = nil) and
     (AControl is TControl) and (TLabel(C).Parent = TControl(AControl).Parent) then
    Result := TLabel(C)
  else
    Result := nil;
end;

class function TFEFormDiff.Deletions(AModel: TFEWizardModel): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(AModel.Changes) do
    if AModel.Changes[I].Selected and
       (AModel.Changes[I].Kind in [ckDelete, ckReplace]) then
      Result := Result + '  ' + AModel.Changes[I].Text + LineEnding;
end;

function HasField(const AQConf: TFEQueryConfig; const AName: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(AQConf.Fields) do
    if SameText(AQConf.Fields[I].FieldName, AName) then Exit(True);
  Result := False;
end;

class procedure TFEFormDiff.Compare(ARoot: TComponent; AModel: TFEWizardModel);
var
  Old: array of TFEFormChange;
  QI, FI: Integer;
  QConf: TFEQueryConfig;

  function Add(AKind: TFEChangeKind; AControl: TComponent;
    const AText: string): Integer;
  var
    I: Integer;
  begin
    Result := Length(AModel.Changes);
    SetLength(AModel.Changes, Result + 1);
    AModel.Changes[Result] := Default(TFEFormChange);
    with AModel.Changes[Result] do
    begin
      Kind        := AKind;
      ControlName := AControl.Name;
      Text        := AText;
      QueryIndex  := QI;
      FieldIndex  := FI;
      for I := 0 to High(Old) do
        if Old[I].Text = AText then Selected := Old[I].Selected;
    end;
  end;

  procedure AddProperty(AControl: TComponent; const AProp, AWhat, AOld,
    ANew: string);
  var
    I: Integer;
  begin
    if AOld = ANew then Exit;
    I := Add(ckProperty, AControl, Format('Alterar %s: %s de %s para %s',
      [AControl.Name, AWhat, AOld, ANew]));
    AModel.Changes[I].Prop     := AProp;
    AModel.Changes[I].NewValue := ANew;
  end;

  { The label or, for a check box, the control itself. }
  procedure CompareCaption(AControl: TComponent; const FM: TFEFieldMapping);
  var
    L: TLabel;
    Holder: TComponent;
    Current: string;
    I: Integer;
  begin
    if TFELayoutEngine.HasOwnCaption(AControl.ClassName) then
      Holder := AControl
    else
    begin
      L := LabelOf(ARoot, AControl, FM.FieldName);
      if L = nil then Exit;
      Holder := L;
    end;
    Current := GetStrProp(Holder, 'Caption');
    if (Current = FM.LabelCaption) or (FM.LabelCaption = '') then Exit;
    I := Add(ckProperty, Holder, Format('Alterar %s: texto de "%s" para "%s"',
      [Holder.Name, Current, FM.LabelCaption]));
    AModel.Changes[I].Prop     := 'Caption';
    AModel.Changes[I].NewValue := FM.LabelCaption;
  end;

  procedure CompareField(const FM: TFEFieldMapping);
  const
    YesNo: array[Boolean] of string = ('não', 'sim');
  var
    C: TComponent;
    L: TLabel;
    I, Places: Integer;
    Known, Current: Boolean;
    Text: string;
  begin
    C := ARoot.FindComponent(FM.ExistingComponentName);
    if C = nil then Exit;

    if not SameText(C.ClassName, FM.ComponentClass) then
    begin
      { The settings are for the other component. A component of an ancestor form
        cannot be deleted here. }
      if csAncestor in C.ComponentState then Exit;
      Text := Format('Trocar %s (%s) por %s', [C.Name, C.ClassName,
        FM.ComponentClass]);
      L := LabelOf(ARoot, C, FM.FieldName);
      if (L <> nil) and TFELayoutEngine.HasOwnCaption(FM.ComponentClass) and
         not (csAncestor in L.ComponentState) then
        Text := Text + ' e excluir ' + L.Name
      else
        L := nil;
      I := Add(ckReplace, C, Text);
      AModel.Changes[I].NewValue := FM.ComponentClass;
      if L <> nil then AModel.Changes[I].LabelName := L.Name;
      Exit;
    end;

    CompareCaption(C, FM);

    if (FM.FieldKind = fkString) and (FM.ValidationRule.MaxLength > 0) and
       IsPublishedProp(C, 'MaxLength') and (GetOrdProp(C, 'MaxLength') > 0) then
      AddProperty(C, 'MaxLength', 'tamanho máximo',
        IntToStr(GetOrdProp(C, 'MaxLength')), IntToStr(FM.ValidationRule.MaxLength));

    if IsPublishedProp(C, 'ReadOnly') then
    begin
      Current := GetOrdProp(C, 'ReadOnly') <> 0;
      if Current <> FM.ReadOnly then
      begin
        I := Add(ckProperty, C, Format('Alterar %s: somente leitura de %s para %s',
          [C.Name, YesNo[Current], YesNo[FM.ReadOnly]]));
        AModel.Changes[I].Prop     := 'ReadOnly';
        AModel.Changes[I].NewValue := BoolToStr(FM.ReadOnly, True);
      end;
    end;

    if SameText(C.ClassName, 'TFloatSpinEdit') then
    begin
      Places := TFEFieldMapper.DecimalsOf(FM, Known);
      if Known then
        AddProperty(C, 'DecimalPlaces', 'casas decimais',
          IntToStr(TFloatSpinEdit(C).DecimalPlaces), IntToStr(Places));
    end;
  end;

  { Name of the field a control was made for, if it is of this dataset. }
  function FieldOf(C: TComponent): string;
  var
    Source: TObject;
    Prefix: string;
  begin
    Result := '';
    if AModel.Mode = cmStandard then
    begin
      Prefix := TFEReuseDetector.OwnerId(QConf.QueryComponentName, '');
      Result := AModel.ControlOwners.Values[C.Name];
      if SameText(Copy(Result, 1, Length(Prefix)), Prefix) then
        Delete(Result, 1, Length(Prefix))
      else
        Result := '';
      Exit;
    end;
    if not IsPublishedProp(C, 'DataField') or
       not IsPublishedProp(C, 'DataSource') then Exit;
    Source := GetObjectProp(C, 'DataSource');
    if (Source is TDataSource) and (TDataSource(Source).DataSet <> nil) and
       SameText(TFEQueryInspector.ComponentPath(ARoot,
         TDataSource(Source).DataSet), QConf.QueryComponentName) then
      Result := GetStrProp(C, 'DataField');
  end;

  procedure FindRemoved;
  var
    CI, I: Integer;
    C: TComponent;
    L: TLabel;
    Field, Text: string;
  begin
    for CI := 0 to ARoot.ComponentCount - 1 do
    begin
      C := ARoot.Components[CI];
      if not (C is TControl) or (csAncestor in C.ComponentState) then Continue;
      Field := FieldOf(C);
      { "A;B" names several fields. }
      if (Field = '') or (Pos(';', Field) > 0) or HasField(QConf, Field) then
        Continue;
      L := LabelOf(ARoot, C, Field);
      if (L <> nil) and (csAncestor in L.ComponentState) then L := nil;
      Text := 'Excluir ' + C.Name;
      if L <> nil then Text := Text + ' e ' + L.Name;
      I := Add(ckDelete, C, Format('%s: %s não tem mais o campo %s',
        [Text, QConf.QueryComponentName, Field]));
      if L <> nil then AModel.Changes[I].LabelName := L.Name;
    end;
  end;

begin
  Old := AModel.Changes;
  AModel.Changes := nil;
  if ARoot = nil then Exit;
  TFEReuseDetector.Detect(ARoot, AModel);
  for QI := 0 to AModel.QueryCount - 1 do
  begin
    QConf := AModel.GetQuery(QI);
    { Without fields nothing is known about the dataset. }
    if Length(QConf.Fields) = 0 then Continue;
    for FI := 0 to High(QConf.Fields) do
      if not QConf.Fields[FI].Excluded and
         (QConf.Fields[FI].ExistingComponentName <> '') then
        CompareField(QConf.Fields[FI]);
    FI := -1;
    FindRemoved;
  end;
end;

end.
