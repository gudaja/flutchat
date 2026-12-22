// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'server.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ServerInfo {

/// Adres bez końcowego `/`; może zawierać podkatalog.
 Uri get baseUrl;/// Wersja `major.minor`, np. `9.1` (tyle serwer podaje bez logowania).
 String get version;/// Nazwa serwera (`Site_Name`); null, gdy pusta albo nieznana.
 String? get name;/// Logo serwera (`Assets_logo`); null, gdy go nie ma albo nie dało się go odczytać.
 ServerLogo? get logo;
/// Create a copy of ServerInfo
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ServerInfoCopyWith<ServerInfo> get copyWith => _$ServerInfoCopyWithImpl<ServerInfo>(this as ServerInfo, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ServerInfo;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ServerInfo&&(identical(other.baseUrl, _this.baseUrl) || other.baseUrl == _this.baseUrl)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.logo, _this.logo) || other.logo == _this.logo));
}


@override
int get hashCode {
  final _this = this as ServerInfo;
  return Object.hash(runtimeType,_this.baseUrl,_this.version,_this.name,_this.logo);
}

@override
String toString() {
  final _this = this as ServerInfo;
  return 'ServerInfo(baseUrl: ${_this.baseUrl}, version: ${_this.version}, name: ${_this.name}, logo: ${_this.logo})';
}


}

/// @nodoc
abstract mixin class $ServerInfoCopyWith<$Res>  {
  factory $ServerInfoCopyWith(ServerInfo value, $Res Function(ServerInfo) _then) = _$ServerInfoCopyWithImpl;
@useResult
$Res call({
 Uri baseUrl, String version, String? name, ServerLogo? logo
});


$ServerLogoCopyWith<$Res>? get logo;

}
/// @nodoc
class _$ServerInfoCopyWithImpl<$Res>
    implements $ServerInfoCopyWith<$Res> {
  _$ServerInfoCopyWithImpl(this._self, this._then);

  final ServerInfo _self;
  final $Res Function(ServerInfo) _then;

/// Create a copy of ServerInfo
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? baseUrl = null,Object? version = null,Object? name = freezed,Object? logo = freezed,}) {
  return _then(ServerInfo(
baseUrl: null == baseUrl ? _self.baseUrl : baseUrl // ignore: cast_nullable_to_non_nullable
as Uri,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,logo: freezed == logo ? _self.logo : logo // ignore: cast_nullable_to_non_nullable
as ServerLogo?,
  ));
}
/// Create a copy of ServerInfo
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ServerLogoCopyWith<$Res>? get logo {
    if (_self.logo == null) {
    return null;
  }

  return $ServerLogoCopyWith<$Res>(_self.logo!, (value) {
    return _then(_self.copyWith(logo: value));
  });
}
}


/// Adds pattern-matching-related methods to [ServerInfo].
extension ServerInfoPatterns on ServerInfo {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ServerInfo value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ServerInfo() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ServerInfo value)  $default,){
final _that = this;
switch (_that) {
case _ServerInfo():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ServerInfo value)?  $default,){
final _that = this;
switch (_that) {
case _ServerInfo() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Uri baseUrl,  String version,  String? name,  ServerLogo? logo)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ServerInfo() when $default != null:
return $default(_that.baseUrl,_that.version,_that.name,_that.logo);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Uri baseUrl,  String version,  String? name,  ServerLogo? logo)  $default,) {final _that = this;
switch (_that) {
case _ServerInfo():
return $default(_that.baseUrl,_that.version,_that.name,_that.logo);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Uri baseUrl,  String version,  String? name,  ServerLogo? logo)?  $default,) {final _that = this;
switch (_that) {
case _ServerInfo() when $default != null:
return $default(_that.baseUrl,_that.version,_that.name,_that.logo);case _:
  return null;

}
}

}

/// @nodoc


class _ServerInfo extends ServerInfo {
  const _ServerInfo({required this.baseUrl, required this.version, this.name, this.logo}): super._();
  

/// Adres bez końcowego `/`; może zawierać podkatalog.
@override final  Uri baseUrl;
/// Wersja `major.minor`, np. `9.1` (tyle serwer podaje bez logowania).
@override final  String version;
/// Nazwa serwera (`Site_Name`); null, gdy pusta albo nieznana.
@override final  String? name;
/// Logo serwera (`Assets_logo`); null, gdy go nie ma albo nie dało się go odczytać.
@override final  ServerLogo? logo;

/// Create a copy of ServerInfo
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ServerInfoCopyWith<_ServerInfo> get copyWith => __$ServerInfoCopyWithImpl<_ServerInfo>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ServerInfo&&(identical(other.baseUrl, baseUrl) || other.baseUrl == baseUrl)&&(identical(other.version, version) || other.version == version)&&(identical(other.name, name) || other.name == name)&&(identical(other.logo, logo) || other.logo == logo));
}


@override
int get hashCode {
    return Object.hash(runtimeType,baseUrl,version,name,logo);
}

@override
String toString() {
    return 'ServerInfo(baseUrl: $baseUrl, version: $version, name: $name, logo: $logo)';
}


}

/// @nodoc
abstract mixin class _$ServerInfoCopyWith<$Res> implements $ServerInfoCopyWith<$Res> {
  factory _$ServerInfoCopyWith(_ServerInfo value, $Res Function(_ServerInfo) _then) = __$ServerInfoCopyWithImpl;
@override @useResult
$Res call({
 Uri baseUrl, String version, String? name, ServerLogo? logo
});


@override $ServerLogoCopyWith<$Res>? get logo;

}
/// @nodoc
class __$ServerInfoCopyWithImpl<$Res>
    implements _$ServerInfoCopyWith<$Res> {
  __$ServerInfoCopyWithImpl(this._self, this._then);

  final _ServerInfo _self;
  final $Res Function(_ServerInfo) _then;

/// Create a copy of ServerInfo
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? baseUrl = null,Object? version = null,Object? name = freezed,Object? logo = freezed,}) {
  return _then(_ServerInfo(
baseUrl: null == baseUrl ? _self.baseUrl : baseUrl // ignore: cast_nullable_to_non_nullable
as Uri,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,logo: freezed == logo ? _self.logo : logo // ignore: cast_nullable_to_non_nullable
as ServerLogo?,
  ));
}

/// Create a copy of ServerInfo
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ServerLogoCopyWith<$Res>? get logo {
    if (_self.logo == null) {
    return null;
  }

  return $ServerLogoCopyWith<$Res>(_self.logo!, (value) {
    return _then(_self.copyWith(logo: value));
  });
}
}

/// @nodoc
mixin _$ServerLogo {

 Uri get url;/// Obrazek wektorowy (SVG): do narysowania potrzebny jest inny dekoder niż dla bitmap.
 bool get isSvg;/// Logo domyślne serwera (`defaultUrl`), czyli znak Rocket.Chat, a nie własne logo
/// przestrzeni roboczej.
 bool get isDefault;
/// Create a copy of ServerLogo
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ServerLogoCopyWith<ServerLogo> get copyWith => _$ServerLogoCopyWithImpl<ServerLogo>(this as ServerLogo, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ServerLogo;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ServerLogo&&(identical(other.url, _this.url) || other.url == _this.url)&&(identical(other.isSvg, _this.isSvg) || other.isSvg == _this.isSvg)&&(identical(other.isDefault, _this.isDefault) || other.isDefault == _this.isDefault));
}


@override
int get hashCode {
  final _this = this as ServerLogo;
  return Object.hash(runtimeType,_this.url,_this.isSvg,_this.isDefault);
}

@override
String toString() {
  final _this = this as ServerLogo;
  return 'ServerLogo(url: ${_this.url}, isSvg: ${_this.isSvg}, isDefault: ${_this.isDefault})';
}


}

/// @nodoc
abstract mixin class $ServerLogoCopyWith<$Res>  {
  factory $ServerLogoCopyWith(ServerLogo value, $Res Function(ServerLogo) _then) = _$ServerLogoCopyWithImpl;
@useResult
$Res call({
 Uri url, bool isSvg, bool isDefault
});




}
/// @nodoc
class _$ServerLogoCopyWithImpl<$Res>
    implements $ServerLogoCopyWith<$Res> {
  _$ServerLogoCopyWithImpl(this._self, this._then);

  final ServerLogo _self;
  final $Res Function(ServerLogo) _then;

/// Create a copy of ServerLogo
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? url = null,Object? isSvg = null,Object? isDefault = null,}) {
  return _then(ServerLogo(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as Uri,isSvg: null == isSvg ? _self.isSvg : isSvg // ignore: cast_nullable_to_non_nullable
as bool,isDefault: null == isDefault ? _self.isDefault : isDefault // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ServerLogo].
extension ServerLogoPatterns on ServerLogo {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ServerLogo value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ServerLogo() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ServerLogo value)  $default,){
final _that = this;
switch (_that) {
case _ServerLogo():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ServerLogo value)?  $default,){
final _that = this;
switch (_that) {
case _ServerLogo() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Uri url,  bool isSvg,  bool isDefault)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ServerLogo() when $default != null:
return $default(_that.url,_that.isSvg,_that.isDefault);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Uri url,  bool isSvg,  bool isDefault)  $default,) {final _that = this;
switch (_that) {
case _ServerLogo():
return $default(_that.url,_that.isSvg,_that.isDefault);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Uri url,  bool isSvg,  bool isDefault)?  $default,) {final _that = this;
switch (_that) {
case _ServerLogo() when $default != null:
return $default(_that.url,_that.isSvg,_that.isDefault);case _:
  return null;

}
}

}

/// @nodoc


class _ServerLogo implements ServerLogo {
  const _ServerLogo({required this.url, required this.isSvg, this.isDefault = false});
  

@override final  Uri url;
/// Obrazek wektorowy (SVG): do narysowania potrzebny jest inny dekoder niż dla bitmap.
@override final  bool isSvg;
/// Logo domyślne serwera (`defaultUrl`), czyli znak Rocket.Chat, a nie własne logo
/// przestrzeni roboczej.
@override@JsonKey() final  bool isDefault;

/// Create a copy of ServerLogo
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ServerLogoCopyWith<_ServerLogo> get copyWith => __$ServerLogoCopyWithImpl<_ServerLogo>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ServerLogo&&(identical(other.url, url) || other.url == url)&&(identical(other.isSvg, isSvg) || other.isSvg == isSvg)&&(identical(other.isDefault, isDefault) || other.isDefault == isDefault));
}


@override
int get hashCode {
    return Object.hash(runtimeType,url,isSvg,isDefault);
}

@override
String toString() {
    return 'ServerLogo(url: $url, isSvg: $isSvg, isDefault: $isDefault)';
}


}

/// @nodoc
abstract mixin class _$ServerLogoCopyWith<$Res> implements $ServerLogoCopyWith<$Res> {
  factory _$ServerLogoCopyWith(_ServerLogo value, $Res Function(_ServerLogo) _then) = __$ServerLogoCopyWithImpl;
@override @useResult
$Res call({
 Uri url, bool isSvg, bool isDefault
});




}
/// @nodoc
class __$ServerLogoCopyWithImpl<$Res>
    implements _$ServerLogoCopyWith<$Res> {
  __$ServerLogoCopyWithImpl(this._self, this._then);

  final _ServerLogo _self;
  final $Res Function(_ServerLogo) _then;

/// Create a copy of ServerLogo
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? url = null,Object? isSvg = null,Object? isDefault = null,}) {
  return _then(_ServerLogo(
url: null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as Uri,isSvg: null == isSvg ? _self.isSvg : isSvg // ignore: cast_nullable_to_non_nullable
as bool,isDefault: null == isDefault ? _self.isDefault : isDefault // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$ServerLicense {

 LicenseStatus get status;/// Aktywne moduły płatne, np. `read-receipt`, `auditing`.
 Set<String> get modules; bool get trial;
/// Create a copy of ServerLicense
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ServerLicenseCopyWith<ServerLicense> get copyWith => _$ServerLicenseCopyWithImpl<ServerLicense>(this as ServerLicense, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ServerLicense;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ServerLicense&&(identical(other.status, _this.status) || other.status == _this.status)&&const DeepCollectionEquality().equals(other.modules, _this.modules)&&(identical(other.trial, _this.trial) || other.trial == _this.trial));
}


@override
int get hashCode {
  final _this = this as ServerLicense;
  return Object.hash(runtimeType,_this.status,const DeepCollectionEquality().hash(_this.modules),_this.trial);
}

@override
String toString() {
  final _this = this as ServerLicense;
  return 'ServerLicense(status: ${_this.status}, modules: ${_this.modules}, trial: ${_this.trial})';
}


}

/// @nodoc
abstract mixin class $ServerLicenseCopyWith<$Res>  {
  factory $ServerLicenseCopyWith(ServerLicense value, $Res Function(ServerLicense) _then) = _$ServerLicenseCopyWithImpl;
@useResult
$Res call({
 LicenseStatus status, Set<String> modules, bool trial
});




}
/// @nodoc
class _$ServerLicenseCopyWithImpl<$Res>
    implements $ServerLicenseCopyWith<$Res> {
  _$ServerLicenseCopyWithImpl(this._self, this._then);

  final ServerLicense _self;
  final $Res Function(ServerLicense) _then;

/// Create a copy of ServerLicense
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? modules = null,Object? trial = null,}) {
  return _then(ServerLicense(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as LicenseStatus,modules: null == modules ? _self.modules : modules // ignore: cast_nullable_to_non_nullable
as Set<String>,trial: null == trial ? _self.trial : trial // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ServerLicense].
extension ServerLicensePatterns on ServerLicense {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ServerLicense value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ServerLicense() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ServerLicense value)  $default,){
final _that = this;
switch (_that) {
case _ServerLicense():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ServerLicense value)?  $default,){
final _that = this;
switch (_that) {
case _ServerLicense() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( LicenseStatus status,  Set<String> modules,  bool trial)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ServerLicense() when $default != null:
return $default(_that.status,_that.modules,_that.trial);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( LicenseStatus status,  Set<String> modules,  bool trial)  $default,) {final _that = this;
switch (_that) {
case _ServerLicense():
return $default(_that.status,_that.modules,_that.trial);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( LicenseStatus status,  Set<String> modules,  bool trial)?  $default,) {final _that = this;
switch (_that) {
case _ServerLicense() when $default != null:
return $default(_that.status,_that.modules,_that.trial);case _:
  return null;

}
}

}

/// @nodoc


class _ServerLicense extends ServerLicense {
  const _ServerLicense({required this.status,  Set<String> modules = const <String>{}, this.trial = false}): _modules = modules,super._();
  

@override final  LicenseStatus status;
/// Aktywne moduły płatne, np. `read-receipt`, `auditing`.
 final  Set<String> _modules;
/// Aktywne moduły płatne, np. `read-receipt`, `auditing`.
@override@JsonKey() Set<String> get modules {
  if (_modules is EqualUnmodifiableSetView) return _modules;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_modules);
}

@override@JsonKey() final  bool trial;

/// Create a copy of ServerLicense
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ServerLicenseCopyWith<_ServerLicense> get copyWith => __$ServerLicenseCopyWithImpl<_ServerLicense>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ServerLicense&&(identical(other.status, status) || other.status == status)&&const DeepCollectionEquality().equals(other.modules, _modules)&&(identical(other.trial, trial) || other.trial == trial));
}


@override
int get hashCode {
    return Object.hash(runtimeType,status,const DeepCollectionEquality().hash(_modules),trial);
}

@override
String toString() {
    return 'ServerLicense(status: $status, modules: $modules, trial: $trial)';
}


}

/// @nodoc
abstract mixin class _$ServerLicenseCopyWith<$Res> implements $ServerLicenseCopyWith<$Res> {
  factory _$ServerLicenseCopyWith(_ServerLicense value, $Res Function(_ServerLicense) _then) = __$ServerLicenseCopyWithImpl;
@override @useResult
$Res call({
 LicenseStatus status, Set<String> modules, bool trial
});




}
/// @nodoc
class __$ServerLicenseCopyWithImpl<$Res>
    implements _$ServerLicenseCopyWith<$Res> {
  __$ServerLicenseCopyWithImpl(this._self, this._then);

  final _ServerLicense _self;
  final $Res Function(_ServerLicense) _then;

/// Create a copy of ServerLicense
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? modules = null,Object? trial = null,}) {
  return _then(_ServerLicense(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as LicenseStatus,modules: null == modules ? _self._modules : modules // ignore: cast_nullable_to_non_nullable
as Set<String>,trial: null == trial ? _self.trial : trial // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
