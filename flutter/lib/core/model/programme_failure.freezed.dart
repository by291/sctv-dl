// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'programme_failure.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ProgrammeFailure {

 String get message; Object? get cause;
/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProgrammeFailureCopyWith<ProgrammeFailure> get copyWith => _$ProgrammeFailureCopyWithImpl<ProgrammeFailure>(this as ProgrammeFailure, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProgrammeFailure&&(identical(other.message, message) || other.message == message)&&const DeepCollectionEquality().equals(other.cause, cause));
}


@override
int get hashCode => Object.hash(runtimeType,message,const DeepCollectionEquality().hash(cause));

@override
String toString() {
  return 'ProgrammeFailure(message: $message, cause: $cause)';
}


}

/// @nodoc
abstract mixin class $ProgrammeFailureCopyWith<$Res>  {
  factory $ProgrammeFailureCopyWith(ProgrammeFailure value, $Res Function(ProgrammeFailure) _then) = _$ProgrammeFailureCopyWithImpl;
@useResult
$Res call({
 String message, Object? cause
});




}
/// @nodoc
class _$ProgrammeFailureCopyWithImpl<$Res>
    implements $ProgrammeFailureCopyWith<$Res> {
  _$ProgrammeFailureCopyWithImpl(this._self, this._then);

  final ProgrammeFailure _self;
  final $Res Function(ProgrammeFailure) _then;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? message = null,Object? cause = freezed,}) {
  return _then(_self.copyWith(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,cause: freezed == cause ? _self.cause : cause ,
  ));
}

}


/// Adds pattern-matching-related methods to [ProgrammeFailure].
extension ProgrammeFailurePatterns on ProgrammeFailure {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( TimeoutFailure value)?  timeout,TResult Function( HttpFailure value)?  http,TResult Function( BusinessFailure value)?  business,TResult Function( MalformedFailure value)?  malformed,TResult Function( NetworkFailure value)?  network,TResult Function( StorageFailure value)?  storage,required TResult orElse(),}){
final _that = this;
switch (_that) {
case TimeoutFailure() when timeout != null:
return timeout(_that);case HttpFailure() when http != null:
return http(_that);case BusinessFailure() when business != null:
return business(_that);case MalformedFailure() when malformed != null:
return malformed(_that);case NetworkFailure() when network != null:
return network(_that);case StorageFailure() when storage != null:
return storage(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( TimeoutFailure value)  timeout,required TResult Function( HttpFailure value)  http,required TResult Function( BusinessFailure value)  business,required TResult Function( MalformedFailure value)  malformed,required TResult Function( NetworkFailure value)  network,required TResult Function( StorageFailure value)  storage,}){
final _that = this;
switch (_that) {
case TimeoutFailure():
return timeout(_that);case HttpFailure():
return http(_that);case BusinessFailure():
return business(_that);case MalformedFailure():
return malformed(_that);case NetworkFailure():
return network(_that);case StorageFailure():
return storage(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( TimeoutFailure value)?  timeout,TResult? Function( HttpFailure value)?  http,TResult? Function( BusinessFailure value)?  business,TResult? Function( MalformedFailure value)?  malformed,TResult? Function( NetworkFailure value)?  network,TResult? Function( StorageFailure value)?  storage,}){
final _that = this;
switch (_that) {
case TimeoutFailure() when timeout != null:
return timeout(_that);case HttpFailure() when http != null:
return http(_that);case BusinessFailure() when business != null:
return business(_that);case MalformedFailure() when malformed != null:
return malformed(_that);case NetworkFailure() when network != null:
return network(_that);case StorageFailure() when storage != null:
return storage(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String message,  Object? cause)?  timeout,TResult Function( int? statusCode,  String message,  Object? cause)?  http,TResult Function( int? code,  String message,  Object? cause)?  business,TResult Function( String message,  Object? cause)?  malformed,TResult Function( String message,  Object? cause)?  network,TResult Function( String message,  Object? cause)?  storage,required TResult orElse(),}) {final _that = this;
switch (_that) {
case TimeoutFailure() when timeout != null:
return timeout(_that.message,_that.cause);case HttpFailure() when http != null:
return http(_that.statusCode,_that.message,_that.cause);case BusinessFailure() when business != null:
return business(_that.code,_that.message,_that.cause);case MalformedFailure() when malformed != null:
return malformed(_that.message,_that.cause);case NetworkFailure() when network != null:
return network(_that.message,_that.cause);case StorageFailure() when storage != null:
return storage(_that.message,_that.cause);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String message,  Object? cause)  timeout,required TResult Function( int? statusCode,  String message,  Object? cause)  http,required TResult Function( int? code,  String message,  Object? cause)  business,required TResult Function( String message,  Object? cause)  malformed,required TResult Function( String message,  Object? cause)  network,required TResult Function( String message,  Object? cause)  storage,}) {final _that = this;
switch (_that) {
case TimeoutFailure():
return timeout(_that.message,_that.cause);case HttpFailure():
return http(_that.statusCode,_that.message,_that.cause);case BusinessFailure():
return business(_that.code,_that.message,_that.cause);case MalformedFailure():
return malformed(_that.message,_that.cause);case NetworkFailure():
return network(_that.message,_that.cause);case StorageFailure():
return storage(_that.message,_that.cause);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String message,  Object? cause)?  timeout,TResult? Function( int? statusCode,  String message,  Object? cause)?  http,TResult? Function( int? code,  String message,  Object? cause)?  business,TResult? Function( String message,  Object? cause)?  malformed,TResult? Function( String message,  Object? cause)?  network,TResult? Function( String message,  Object? cause)?  storage,}) {final _that = this;
switch (_that) {
case TimeoutFailure() when timeout != null:
return timeout(_that.message,_that.cause);case HttpFailure() when http != null:
return http(_that.statusCode,_that.message,_that.cause);case BusinessFailure() when business != null:
return business(_that.code,_that.message,_that.cause);case MalformedFailure() when malformed != null:
return malformed(_that.message,_that.cause);case NetworkFailure() when network != null:
return network(_that.message,_that.cause);case StorageFailure() when storage != null:
return storage(_that.message,_that.cause);case _:
  return null;

}
}

}

/// @nodoc


class TimeoutFailure extends ProgrammeFailure {
  const TimeoutFailure({this.message = '请求超时，请稍后重试', this.cause}): super._();
  

@override@JsonKey() final  String message;
@override final  Object? cause;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TimeoutFailureCopyWith<TimeoutFailure> get copyWith => _$TimeoutFailureCopyWithImpl<TimeoutFailure>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TimeoutFailure&&(identical(other.message, message) || other.message == message)&&const DeepCollectionEquality().equals(other.cause, cause));
}


@override
int get hashCode => Object.hash(runtimeType,message,const DeepCollectionEquality().hash(cause));

@override
String toString() {
  return 'ProgrammeFailure.timeout(message: $message, cause: $cause)';
}


}

/// @nodoc
abstract mixin class $TimeoutFailureCopyWith<$Res> implements $ProgrammeFailureCopyWith<$Res> {
  factory $TimeoutFailureCopyWith(TimeoutFailure value, $Res Function(TimeoutFailure) _then) = _$TimeoutFailureCopyWithImpl;
@override @useResult
$Res call({
 String message, Object? cause
});




}
/// @nodoc
class _$TimeoutFailureCopyWithImpl<$Res>
    implements $TimeoutFailureCopyWith<$Res> {
  _$TimeoutFailureCopyWithImpl(this._self, this._then);

  final TimeoutFailure _self;
  final $Res Function(TimeoutFailure) _then;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,Object? cause = freezed,}) {
  return _then(TimeoutFailure(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,cause: freezed == cause ? _self.cause : cause ,
  ));
}


}

/// @nodoc


class HttpFailure extends ProgrammeFailure {
  const HttpFailure({this.statusCode, this.message = '服务响应异常，请稍后重试', this.cause}): super._();
  

 final  int? statusCode;
@override@JsonKey() final  String message;
@override final  Object? cause;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HttpFailureCopyWith<HttpFailure> get copyWith => _$HttpFailureCopyWithImpl<HttpFailure>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is HttpFailure&&(identical(other.statusCode, statusCode) || other.statusCode == statusCode)&&(identical(other.message, message) || other.message == message)&&const DeepCollectionEquality().equals(other.cause, cause));
}


@override
int get hashCode => Object.hash(runtimeType,statusCode,message,const DeepCollectionEquality().hash(cause));

@override
String toString() {
  return 'ProgrammeFailure.http(statusCode: $statusCode, message: $message, cause: $cause)';
}


}

/// @nodoc
abstract mixin class $HttpFailureCopyWith<$Res> implements $ProgrammeFailureCopyWith<$Res> {
  factory $HttpFailureCopyWith(HttpFailure value, $Res Function(HttpFailure) _then) = _$HttpFailureCopyWithImpl;
@override @useResult
$Res call({
 int? statusCode, String message, Object? cause
});




}
/// @nodoc
class _$HttpFailureCopyWithImpl<$Res>
    implements $HttpFailureCopyWith<$Res> {
  _$HttpFailureCopyWithImpl(this._self, this._then);

  final HttpFailure _self;
  final $Res Function(HttpFailure) _then;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? statusCode = freezed,Object? message = null,Object? cause = freezed,}) {
  return _then(HttpFailure(
statusCode: freezed == statusCode ? _self.statusCode : statusCode // ignore: cast_nullable_to_non_nullable
as int?,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,cause: freezed == cause ? _self.cause : cause ,
  ));
}


}

/// @nodoc


class BusinessFailure extends ProgrammeFailure {
  const BusinessFailure({this.code, this.message = '接口返回业务异常', this.cause}): super._();
  

 final  int? code;
@override@JsonKey() final  String message;
@override final  Object? cause;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BusinessFailureCopyWith<BusinessFailure> get copyWith => _$BusinessFailureCopyWithImpl<BusinessFailure>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BusinessFailure&&(identical(other.code, code) || other.code == code)&&(identical(other.message, message) || other.message == message)&&const DeepCollectionEquality().equals(other.cause, cause));
}


@override
int get hashCode => Object.hash(runtimeType,code,message,const DeepCollectionEquality().hash(cause));

@override
String toString() {
  return 'ProgrammeFailure.business(code: $code, message: $message, cause: $cause)';
}


}

/// @nodoc
abstract mixin class $BusinessFailureCopyWith<$Res> implements $ProgrammeFailureCopyWith<$Res> {
  factory $BusinessFailureCopyWith(BusinessFailure value, $Res Function(BusinessFailure) _then) = _$BusinessFailureCopyWithImpl;
@override @useResult
$Res call({
 int? code, String message, Object? cause
});




}
/// @nodoc
class _$BusinessFailureCopyWithImpl<$Res>
    implements $BusinessFailureCopyWith<$Res> {
  _$BusinessFailureCopyWithImpl(this._self, this._then);

  final BusinessFailure _self;
  final $Res Function(BusinessFailure) _then;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? code = freezed,Object? message = null,Object? cause = freezed,}) {
  return _then(BusinessFailure(
code: freezed == code ? _self.code : code // ignore: cast_nullable_to_non_nullable
as int?,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,cause: freezed == cause ? _self.cause : cause ,
  ));
}


}

/// @nodoc


class MalformedFailure extends ProgrammeFailure {
  const MalformedFailure({this.message = '数据格式异常，无法解析', this.cause}): super._();
  

@override@JsonKey() final  String message;
@override final  Object? cause;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MalformedFailureCopyWith<MalformedFailure> get copyWith => _$MalformedFailureCopyWithImpl<MalformedFailure>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MalformedFailure&&(identical(other.message, message) || other.message == message)&&const DeepCollectionEquality().equals(other.cause, cause));
}


@override
int get hashCode => Object.hash(runtimeType,message,const DeepCollectionEquality().hash(cause));

@override
String toString() {
  return 'ProgrammeFailure.malformed(message: $message, cause: $cause)';
}


}

/// @nodoc
abstract mixin class $MalformedFailureCopyWith<$Res> implements $ProgrammeFailureCopyWith<$Res> {
  factory $MalformedFailureCopyWith(MalformedFailure value, $Res Function(MalformedFailure) _then) = _$MalformedFailureCopyWithImpl;
@override @useResult
$Res call({
 String message, Object? cause
});




}
/// @nodoc
class _$MalformedFailureCopyWithImpl<$Res>
    implements $MalformedFailureCopyWith<$Res> {
  _$MalformedFailureCopyWithImpl(this._self, this._then);

  final MalformedFailure _self;
  final $Res Function(MalformedFailure) _then;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,Object? cause = freezed,}) {
  return _then(MalformedFailure(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,cause: freezed == cause ? _self.cause : cause ,
  ));
}


}

/// @nodoc


class NetworkFailure extends ProgrammeFailure {
  const NetworkFailure({this.message = '网络连接失败，请检查网络后重试', this.cause}): super._();
  

@override@JsonKey() final  String message;
@override final  Object? cause;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NetworkFailureCopyWith<NetworkFailure> get copyWith => _$NetworkFailureCopyWithImpl<NetworkFailure>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NetworkFailure&&(identical(other.message, message) || other.message == message)&&const DeepCollectionEquality().equals(other.cause, cause));
}


@override
int get hashCode => Object.hash(runtimeType,message,const DeepCollectionEquality().hash(cause));

@override
String toString() {
  return 'ProgrammeFailure.network(message: $message, cause: $cause)';
}


}

/// @nodoc
abstract mixin class $NetworkFailureCopyWith<$Res> implements $ProgrammeFailureCopyWith<$Res> {
  factory $NetworkFailureCopyWith(NetworkFailure value, $Res Function(NetworkFailure) _then) = _$NetworkFailureCopyWithImpl;
@override @useResult
$Res call({
 String message, Object? cause
});




}
/// @nodoc
class _$NetworkFailureCopyWithImpl<$Res>
    implements $NetworkFailureCopyWith<$Res> {
  _$NetworkFailureCopyWithImpl(this._self, this._then);

  final NetworkFailure _self;
  final $Res Function(NetworkFailure) _then;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,Object? cause = freezed,}) {
  return _then(NetworkFailure(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,cause: freezed == cause ? _self.cause : cause ,
  ));
}


}

/// @nodoc


class StorageFailure extends ProgrammeFailure {
  const StorageFailure({this.message = '本地存储读写失败', this.cause}): super._();
  

@override@JsonKey() final  String message;
@override final  Object? cause;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StorageFailureCopyWith<StorageFailure> get copyWith => _$StorageFailureCopyWithImpl<StorageFailure>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is StorageFailure&&(identical(other.message, message) || other.message == message)&&const DeepCollectionEquality().equals(other.cause, cause));
}


@override
int get hashCode => Object.hash(runtimeType,message,const DeepCollectionEquality().hash(cause));

@override
String toString() {
  return 'ProgrammeFailure.storage(message: $message, cause: $cause)';
}


}

/// @nodoc
abstract mixin class $StorageFailureCopyWith<$Res> implements $ProgrammeFailureCopyWith<$Res> {
  factory $StorageFailureCopyWith(StorageFailure value, $Res Function(StorageFailure) _then) = _$StorageFailureCopyWithImpl;
@override @useResult
$Res call({
 String message, Object? cause
});




}
/// @nodoc
class _$StorageFailureCopyWithImpl<$Res>
    implements $StorageFailureCopyWith<$Res> {
  _$StorageFailureCopyWithImpl(this._self, this._then);

  final StorageFailure _self;
  final $Res Function(StorageFailure) _then;

/// Create a copy of ProgrammeFailure
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? message = null,Object? cause = freezed,}) {
  return _then(StorageFailure(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,cause: freezed == cause ? _self.cause : cause ,
  ));
}


}

// dart format on
