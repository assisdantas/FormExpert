unit FE_Types;

{$mode objfpc}{$H+}

interface

uses
  Types;

type
  TFEComponentMode = (cmDataAware, cmStandard);
  TFELayoutMode    = (lmColumns, lmTabs, lmGroups);
  TFEFieldKind     = (fkString, fkInteger, fkLargeInt, fkFloat, fkBoolean,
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
    SuggestedValues:       string;  // of a check box, from a rule of the user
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
    HasDecimals:           Boolean; // Decimals was set by the user
    Decimals:              Integer;
    CheckValues:           string;  // "S;N", set by the user; '' = automatic
    { The list of a TDBLookupComboBox on a normal field. A lookup field of the
      dataset brings its own. }
    LookupDataset:         string;  // path, as in TFEQueryConfig
    LookupKey:             string;
    LookupDisplay:         string;
    ExistingComponentName: string;  // filled by FE_ReuseDetector
    AdoptedFrom:           string;  // control ComponentClass was taken from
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

  TFEChangeKind = (ckProperty, ckReplace, ckDelete);

  { A difference between the form and the fields; see FE_FormDiff. }
  TFEFormChange = record
    Kind:        TFEChangeKind;
    QueryIndex:  Integer;
    FieldIndex:  Integer;    // -1: the field does not exist any more
    ControlName: string;
    LabelName:   string;     // deleted together with the control
    Prop:        string;     // ckProperty
    NewValue:    string;     // of Prop or, for ckReplace, the class
    Text:        string;     // for the user
    Selected:    Boolean;
  end;

  TFEFormChanges = array of TFEFormChange;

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
  FE_MAX_DECIMALS = 15;   // what a Double holds

  FE_NUMBER_KINDS = [fkInteger, fkLargeInt, fkFloat];

  { TFEWizardModel.TargetContainer for the form itself; not a valid name. }
  FE_TARGET_FORM = '.';

implementation

end.
