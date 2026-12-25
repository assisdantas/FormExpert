unit FE_Types;

{$mode objfpc}{$H+}

interface

type
  TFEComponentMode = (cmDataAware, cmStandard);
  TFELayoutMode    = (lmColumns, lmTabs, lmGroups);
  TFEFieldKind     = (fkString, fkInteger, fkFloat, fkBoolean,
                      fkDate, fkTime, fkDateTime, fkMemo, fkBlob,
                      fkAutoInc, fkUnknown);

  TStringArray = array of string;

  TFEValidationRule = record
    Required:   Boolean;
    HasMin:     Boolean;   // False = no lower limit (MinValue is ignored)
    HasMax:     Boolean;   // False = no upper limit (MaxValue is ignored)
    MinValue:   Extended;
    MaxValue:   Extended;
    MinLength:  Integer;
    MaxLength:  Integer;
  end;

  TFEFieldMapping = record
    FieldName:             string;
    FieldKind:             TFEFieldKind;
    SuggestedClass:        string;  // read-only, computed by FE_FieldMapper
    ComponentClass:        string;  // may be overridden by the user
    UserOverridden:        Boolean; // True when user changed ComponentClass manually
    LabelCaption:          string;
    Hint:                  string;
    TabName:               string;
    GroupName:             string;
    ColumnIndex:           Integer;
    Width:                 Integer;
    Height:                Integer;
    EventStubs:            TStringArray;
    ValidationRule:        TFEValidationRule;
    ExistingComponentName: string;  // filled by FE_ReuseDetector
    GeneratedName:         string;  // control on the form; set by the generator
  end;

  TFEFieldMappings = array of TFEFieldMapping;

  TFEQueryConfig = record
    QueryComponentName: string;
    DataSourceName:     string;
    TabCaption:         string;
    Fields:             TFEFieldMappings;
  end;

  TFEQueryConfigs = array of TFEQueryConfig;

const
  FE_CTRL_W   = 140;
  FE_CTRL_H   = 22;
  FE_LABEL_H  = 18;
  FE_MARGIN   = 8;
  FE_ROW_GAP  = 10;   // vertical space between two rows
  FE_MAX_COLUMNS = 6;

implementation

end.
