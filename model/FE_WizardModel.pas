unit FE_WizardModel;

{$mode objfpc}{$H+}

interface

uses
  Classes, FE_Types;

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
    GenerateEventStubs:      Boolean;
    ExportJsonAfterGenerate: Boolean;
    TargetFormClassName:     string;
    TargetUnitFile:          string;

    constructor Create;

    procedure AddQuery(const AConfig: TFEQueryConfig);
    procedure ClearQueries;
    function  QueryCount: Integer;
    function  GetQuery(AIndex: Integer): TFEQueryConfig;
    procedure SetQuery(AIndex: Integer; const AConfig: TFEQueryConfig);
    function  TotalFieldCount: Integer;

    { Rebuild SuggestedClass for every field when mode changes,
      preserving manual overrides (UserOverridden = True). }
    procedure RefreshSuggestions;
  end;

implementation

uses
  FE_FieldMapper;

constructor TFEWizardModel.Create;
begin
  inherited Create;
  Mode                    := cmDataAware;
  LayoutMode              := lmColumns;
  ColumnCount             := 2;
  UseScrollBox            := True;
  UsePageControl          := False;
  GenerateEventStubs      := False;
  ExportJsonAfterGenerate := False;
  SetLength(FQueries, 0);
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

function TFEWizardModel.TotalFieldCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(FQueries) do
    Inc(Result, Length(FQueries[I].Fields));
end;

procedure TFEWizardModel.RefreshSuggestions;
var
  QI, FI: Integer;
  Suggested: string;
begin
  for QI := 0 to High(FQueries) do
    for FI := 0 to High(FQueries[QI].Fields) do
      with FQueries[QI].Fields[FI] do
      begin
        Suggested := TFEFieldMapper.KindToComponentClass(FieldKind, Mode);
        SuggestedClass := Suggested;
        if not UserOverridden then
          ComponentClass := Suggested;
      end;
end;

end.
