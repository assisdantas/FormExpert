unit FE_Types;

{$mode objfpc}{$H+}

interface

uses
  Types;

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

  TFEFieldOrigin = (foData, foCalculated, foLookup);

  { What the dataset says about a field. Kept next to the settings the user can
    change, so that a later change in the dataset only replaces the others. }
  TFEFieldSource = record
    Known:     Boolean;   // False in files of older versions
    Caption:   string;
    Origin:    TFEFieldOrigin;
    Hidden:    Boolean;
    ReadOnly:  Boolean;
    Required:  Boolean;
    MaxLength: Integer;
    Decimals:  Integer;   // -1 = unknown
  end;

  TFEFieldMapping = record
    FieldName:             string;
    FieldKind:             TFEFieldKind;
    Source:                TFEFieldSource;
    Excluded:              Boolean; // the user does not want this field
    ReadOnly:              Boolean;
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
    Rebinds:               Boolean; // the existing control has lost its binding
    AreaIndex:             Integer; // into TFEWizardModel.Areas; -1 = none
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

  TFEExistingState = (esOther, esKept, esRebound);

  { A control already on the form, for the preview. }
  TFEExistingBox = record
    Bounds:      TRect;
    Text:        string;
    IsContainer: Boolean;
    IsLabel:     Boolean;
    State:       TFEExistingState;   // whether it stands for one of the fields
  end;

  { A container that receives fields, and its free part. }
  TFETargetArea = record
    Container:     string;    // component name; '' = the form itself
    Path:          string;    // for the user
    Caption:       string;    // of a group box or page
    IsPageControl: Boolean;   // the fields go on new pages of it
    Scrolls:       Boolean;   // a TScrollBox already
    NoTabs:        Boolean;   // on a page, so no page control inside
    HasFields:     Boolean;   // False = only shown in the preview
    HasRoom:       Boolean;
    Overflow:      Boolean;   // starts below the visible part
    Left, Top, Width, Height:  Integer;
    ClientWidth, ClientHeight: Integer;
    Existing:      array of TFEExistingBox;
  end;

const
  FE_CTRL_W   = 140;
  FE_CTRL_H   = 22;
  FE_LABEL_H  = 18;
  FE_MARGIN   = 8;
  FE_ROW_GAP  = 10;   // vertical space between two rows
  FE_MAX_COLUMNS = 6;

  { TFEWizardModel.TargetContainer for the form itself; not a valid name. }
  FE_TARGET_FORM = '.';

implementation

end.
