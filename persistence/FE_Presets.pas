unit FE_Presets;

{$mode objfpc}{$H+}

{ Settings to reuse in any form: the options of steps 1, 4 and 7 and, if the user
  wants, the settings of the fields. A preset is a configuration file (see
  FE_JsonSerializer) without the names of the form it came from, so that step 2
  matches its fields with any dataset. }

interface

uses
  Classes, SysUtils, FE_Types, FE_WizardModel;

const
  FE_BUILTIN_PRESETS: array[0..2] of string = (
    'Cadastro simples', 'Cadastro em abas', 'Filtro de pesquisa');

type
  TFEPresets = class
  public
    { Those of the user, sorted. }
    class procedure List(const AFolder: string; ANames: TStrings);
    class function  FileNameOf(const AFolder, AName: string): string;
    { Why AName cannot be used, or ''. }
    class function  NameProblem(const AName: string): string;

    class procedure Save(AModel: TFEWizardModel; const AFolder, AName: string;
      AWithFields: Boolean);
    { Keeps the target container and, if the preset has no fields, also the
      fields. Returns whether it has fields. Raises an exception with AModel
      unchanged if the file is not valid. }
    class function  Apply(AModel: TFEWizardModel;
      const AFolder, AName: string): Boolean;
    class procedure ApplyBuiltIn(AModel: TFEWizardModel; AIndex: Integer);
  end;

implementation

uses
  StrUtils, LazFileUtils, FE_JsonSerializer;

const
  PRESET_EXT = '.json';

class procedure TFEPresets.List(const AFolder: string; ANames: TStrings);
var
  Info: TSearchRec;
  Names: TStringList;
begin
  Names := TStringList.Create;
  try
    if FindFirst(AppendPathDelim(AFolder) + '*' + PRESET_EXT, faAnyFile, Info) = 0 then
    try
      repeat
        if (Info.Attr and faDirectory) = 0 then
          Names.Add(ChangeFileExt(Info.Name, ''));
      until FindNext(Info) <> 0;
    finally
      FindClose(Info);
    end;
    Names.Sort;
    ANames.Assign(Names);
  finally
    Names.Free;
  end;
end;

class function TFEPresets.FileNameOf(const AFolder, AName: string): string;
begin
  Result := AppendPathDelim(AFolder) + AName + PRESET_EXT;
end;

class function TFEPresets.NameProblem(const AName: string): string;
const
  { Windows opens a device instead of a file, whatever the extension. }
  Devices: array[0..3] of string = ('CON', 'PRN', 'AUX', 'NUL');
var
  C: Char;
begin
  Result := '';
  if Trim(AName) = '' then Exit('Informe um nome para o preset.');
  if AnsiIndexText(AName, FE_BUILTIN_PRESETS) >= 0 then
    Exit('Este nome é de um preset do próprio FormExpert. Escolha outro.');
  for C in AName do
    if C in [#0..#31, '\', '/', ':', '*', '?', '"', '<', '>', '|'] then
      Exit('O nome não pode ter \ / : * ? " < > |');
  if (AName <> Trim(AName)) or (AName[1] = '.') or
     (AName[Length(AName)] = '.') or (Length(AName) > 100) or
     (AnsiIndexText(AName, Devices) >= 0) then
    Exit('Este nome não serve para um arquivo. Escolha outro.');
end;

class procedure TFEPresets.Save(AModel: TFEWizardModel;
  const AFolder, AName: string; AWithFields: Boolean);
var
  Preset: TFEWizardModel;
  QConf: TFEQueryConfig;
  I: Integer;
begin
  Preset := TFEWizardModel.Create;
  try
    Preset.AssignOptions(AModel);
    if AWithFields then
      for I := 0 to AModel.QueryCount - 1 do
      begin
        QConf := AModel.GetQuery(I);
        { A caption that is just the name of the dataset is not a choice. }
        if AnsiEndsText('.' + QConf.TabCaption, '.' + QConf.QueryComponentName) then
          QConf.TabCaption := '';
        QConf.QueryComponentName := '';
        QConf.DataSourceName     := '';
        Preset.AddQuery(QConf);
      end;
    if not ForceDirectories(AFolder) then
      raise Exception.Create('Não foi possível criar a pasta ' + AFolder);
    TFEJsonSerializer.SaveToFile(Preset, FileNameOf(AFolder, AName));
  finally
    Preset.Free;
  end;
end;

class function TFEPresets.Apply(AModel: TFEWizardModel;
  const AFolder, AName: string): Boolean;
var
  Preset: TFEWizardModel;
begin
  Preset := TFEWizardModel.Create;
  try
    TFEJsonSerializer.LoadFromFile(Preset, FileNameOf(AFolder, AName));
    AModel.AssignOptions(Preset);
    Result := Preset.QueryCount > 0;
    if Result then
      AModel.AssignQueries(Preset);
  finally
    Preset.Free;
  end;
end;

class procedure TFEPresets.ApplyBuiltIn(AModel: TFEWizardModel; AIndex: Integer);
var
  Preset: TFEWizardModel;
begin
  Preset := TFEWizardModel.Create;   // with the defaults
  try
    case AIndex of
      0: Preset.ColumnCount := 1;
      1: Preset.LayoutMode := lmTabs;
      2: begin
           Preset.Mode               := cmStandard;
           Preset.ColumnCount        := 3;
           Preset.GenerateValidation := False;
         end;
    end;
    AModel.AssignOptions(Preset);
  finally
    Preset.Free;
  end;
end;

end.
