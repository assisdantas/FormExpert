unit FE_LayoutEngine;

{$mode objfpc}{$H+}

interface

uses
  FE_Types;

type
  TFELayoutEngine = class
  public
    { Fills ColumnIndex, Width and Height for every mapping according to the
      chosen LayoutMode and ColumnCount.  Positions (X/Y) are not stored in
      TFEFieldMapping; they are computed on-the-fly at generation time. }
    class procedure ComputeColumns(var AMappings: TFEFieldMappings;
      AColumnCount: Integer);

    { Returns the pixel height needed to render all mappings given the
      column count and form width.  Used by the ScrollBox decision. }
    class function TotalHeight(const AMappings: TFEFieldMappings;
      AColumnCount, AFormWidth: Integer): Integer;

    { True if TotalHeight exceeds AFormHeight. }
    class function NeedsScrollBox(const AMappings: TFEFieldMappings;
      AColumnCount, AFormWidth, AFormHeight: Integer): Boolean;

    { Pixel X for a given column index. }
    class function ColX(AColIndex, AColumnCount, AFormWidth: Integer): Integer;

    { Pixel Y for a given row inside a column. }
    class function RowY(ARowInCol: Integer): Integer;
  end;

implementation

class procedure TFELayoutEngine.ComputeColumns(var AMappings: TFEFieldMappings;
  AColumnCount: Integer);
var
  I: Integer;
begin
  if AColumnCount < 1 then AColumnCount := 1;
  for I := 0 to High(AMappings) do
    AMappings[I].ColumnIndex := I mod AColumnCount;
end;

class function TFELayoutEngine.TotalHeight(const AMappings: TFEFieldMappings;
  AColumnCount, AFormWidth: Integer): Integer;
var
  MaxRows: Integer;
begin
  if AColumnCount < 1 then AColumnCount := 1;
  MaxRows := (Length(AMappings) + AColumnCount - 1) div AColumnCount;
  Result  := FE_MARGIN + MaxRows * FE_ROW_H + FE_MARGIN;
end;

class function TFELayoutEngine.NeedsScrollBox(const AMappings: TFEFieldMappings;
  AColumnCount, AFormWidth, AFormHeight: Integer): Boolean;
begin
  Result := TotalHeight(AMappings, AColumnCount, AFormWidth) > AFormHeight;
end;

class function TFELayoutEngine.ColX(AColIndex, AColumnCount,
  AFormWidth: Integer): Integer;
var
  ColWidth: Integer;
begin
  if AColumnCount < 1 then AColumnCount := 1;
  ColWidth := (AFormWidth - FE_MARGIN * (AColumnCount + 1)) div AColumnCount;
  Result   := FE_MARGIN + AColIndex * (ColWidth + FE_MARGIN);
end;

class function TFELayoutEngine.RowY(ARowInCol: Integer): Integer;
begin
  Result := FE_MARGIN + ARowInCol * FE_ROW_H;
end;

end.
