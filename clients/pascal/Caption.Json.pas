unit Caption.Json;
{ ============================================================================
  Caption.Json - the only place in the zCaption-LF Pascal bridge that touches
  JSON internals (non-mutating lookups, fresh-root parsing, UTF-8 bytes on wire).
  Same conventions as TTS.Json / CTranslate2.Json / Laya.Json.
  ============================================================================ }
{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF FPC}

interface

uses
  SysUtils, Classes,
  Z.Core, Z.PascalStrings, Z.UPascalStrings, Z.Json, Z.UnicodeMixedLib, Z.ListEngine,
  Caption.Types;

function CAPParseBytes(const buff: TBytes): TZ_JsonObject;
function CAPParseText(const s: TPascalString): TZ_JsonObject;
function CAPJsonBytes(root: TZ_JsonObject): TBytes;

function CAPGetS(root: TZ_JsonObject; const Name: string): TPascalString; overload;
function CAPGetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString; overload;
function CAPGetF(root: TZ_JsonObject; const Name: string; Def: Double = 0): Double;
function CAPGetI(root: TZ_JsonObject; const Name: string; Def: Integer = 0): Integer;
function CAPGetI64(root: TZ_JsonObject; const Name: string; Def: Int64 = 0): Int64;
function CAPGetB(root: TZ_JsonObject; const Name: string; Def: Boolean = False): Boolean;

function CAPObj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
function CAPArr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
function CAPGetStrArray(root: TZ_JsonObject; const Name: string): TCAPTIONStringArray;

function CAPNewObject: TZ_JsonObject;
procedure CAPSetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString); overload;
procedure CAPSetS(root: TZ_JsonObject; const Name: string; const Value: string); overload;
procedure CAPSetF(root: TZ_JsonObject; const Name: string; Value: Double);
procedure CAPSetI(root: TZ_JsonObject; const Name: string; Value: Integer);

implementation

function CAPParseBytes(const buff: TBytes): TZ_JsonObject;
begin
  Result := nil;
  if Length(buff) = 0 then
    Exit;
  Result := TZ_JsonObject.Create;
  try
    Result.Parae(buff);
    if Result.Count < 0 then
      FreeAndNil(Result);
  except
    FreeAndNil(Result);
  end;
end;

function CAPParseText(const s: TPascalString): TZ_JsonObject;
begin
  Result := CAPParseBytes(s.Bytes);
end;

function CAPJsonBytes(root: TZ_JsonObject): TBytes;
var
  js: TZ_JsonString;
begin
  Result := nil;
  if root = nil then
    Exit;
  js := root.ToJSONString(False);
  Result := js.Bytes;
end;

function CAPGetS(root: TZ_JsonObject; const Name: string): TPascalString;
begin
  Result := CAPGetS(root, Name, '');
end;

function CAPGetS(root: TZ_JsonObject; const Name: string; const Def: TPascalString): TPascalString;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.S[Name]
  else
    Result := Def;
end;

function CAPGetF(root: TZ_JsonObject; const Name: string; Def: Double): Double;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.F[Name]
  else
    Result := Def;
end;

function CAPGetI(root: TZ_JsonObject; const Name: string; Def: Integer): Integer;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.I[Name]
  else
    Result := Def;
end;

function CAPGetI64(root: TZ_JsonObject; const Name: string; Def: Int64): Int64;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.L[Name]
  else
    Result := Def;
end;

function CAPGetB(root: TZ_JsonObject; const Name: string; Def: Boolean): Boolean;
begin
  if (root <> nil) and root.Exists(Name) then
    Result := root.B[Name]
  else
    Result := Def;
end;

function CAPObj(root: TZ_JsonObject; const Name: string): TZ_JsonObject;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.O[Name];
  except
    Result := nil;
  end;
end;

function CAPArr(root: TZ_JsonObject; const Name: string): TZ_JsonArray;
begin
  Result := nil;
  if (root = nil) or (not root.Exists(Name)) then
    Exit;
  try
    Result := root.A[Name];
  except
    Result := nil;
  end;
end;

function CAPGetStrArray(root: TZ_JsonObject; const Name: string): TCAPTIONStringArray;
var
  arr: TZ_JsonArray;
  i: Integer;
begin
  Result := nil;
  arr := CAPArr(root, Name);
  if arr = nil then
    Exit;
  SetLength(Result, arr.Count);
  for i := 0 to arr.Count - 1 do
    Result[i] := TPascalString(arr.S[i]);
end;

function CAPNewObject: TZ_JsonObject;
begin
  Result := TZ_JsonObject.Create;
end;

procedure CAPSetS(root: TZ_JsonObject; const Name: string; const Value: TPascalString);
begin
  if root <> nil then
    root.S[Name] := Value.Text;
end;

procedure CAPSetS(root: TZ_JsonObject; const Name: string; const Value: string);
begin
  if root <> nil then
    root.S[Name] := Value;
end;

procedure CAPSetF(root: TZ_JsonObject; const Name: string; Value: Double);
begin
  if root <> nil then
    root.F[Name] := Value;
end;

procedure CAPSetI(root: TZ_JsonObject; const Name: string; Value: Integer);
begin
  if root <> nil then
    root.I[Name] := Value;
end;

end.