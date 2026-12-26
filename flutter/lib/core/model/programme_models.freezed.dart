// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'programme_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$Programme {

/// Upstream programme identifier.
 String get id;/// Display name of the programme (for example, `四川新闻联播`).
 String get name;/// Validated cover image URL, or `null` when absent or rejected.
 String? get coverUrl;
/// Create a copy of Programme
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProgrammeCopyWith<Programme> get copyWith => _$ProgrammeCopyWithImpl<Programme>(this as Programme, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Programme&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl));
}


@override
int get hashCode => Object.hash(runtimeType,id,name,coverUrl);

@override
String toString() {
  return 'Programme(id: $id, name: $name, coverUrl: $coverUrl)';
}


}

/// @nodoc
abstract mixin class $ProgrammeCopyWith<$Res>  {
  factory $ProgrammeCopyWith(Programme value, $Res Function(Programme) _then) = _$ProgrammeCopyWithImpl;
@useResult
$Res call({
 String id, String name, String? coverUrl
});




}
/// @nodoc
class _$ProgrammeCopyWithImpl<$Res>
    implements $ProgrammeCopyWith<$Res> {
  _$ProgrammeCopyWithImpl(this._self, this._then);

  final Programme _self;
  final $Res Function(Programme) _then;

/// Create a copy of Programme
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? coverUrl = freezed,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [Programme].
extension ProgrammePatterns on Programme {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Programme value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Programme() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Programme value)  $default,){
final _that = this;
switch (_that) {
case _Programme():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Programme value)?  $default,){
final _that = this;
switch (_that) {
case _Programme() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String? coverUrl)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Programme() when $default != null:
return $default(_that.id,_that.name,_that.coverUrl);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String? coverUrl)  $default,) {final _that = this;
switch (_that) {
case _Programme():
return $default(_that.id,_that.name,_that.coverUrl);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String? coverUrl)?  $default,) {final _that = this;
switch (_that) {
case _Programme() when $default != null:
return $default(_that.id,_that.name,_that.coverUrl);case _:
  return null;

}
}

}

/// @nodoc


class _Programme implements Programme {
  const _Programme({required this.id, required this.name, required this.coverUrl});
  

/// Upstream programme identifier.
@override final  String id;
/// Display name of the programme (for example, `四川新闻联播`).
@override final  String name;
/// Validated cover image URL, or `null` when absent or rejected.
@override final  String? coverUrl;

/// Create a copy of Programme
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProgrammeCopyWith<_Programme> get copyWith => __$ProgrammeCopyWithImpl<_Programme>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Programme&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl));
}


@override
int get hashCode => Object.hash(runtimeType,id,name,coverUrl);

@override
String toString() {
  return 'Programme(id: $id, name: $name, coverUrl: $coverUrl)';
}


}

/// @nodoc
abstract mixin class _$ProgrammeCopyWith<$Res> implements $ProgrammeCopyWith<$Res> {
  factory _$ProgrammeCopyWith(_Programme value, $Res Function(_Programme) _then) = __$ProgrammeCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String? coverUrl
});




}
/// @nodoc
class __$ProgrammeCopyWithImpl<$Res>
    implements _$ProgrammeCopyWith<$Res> {
  __$ProgrammeCopyWithImpl(this._self, this._then);

  final _Programme _self;
  final $Res Function(_Programme) _then;

/// Create a copy of Programme
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? coverUrl = freezed,}) {
  return _then(_Programme(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

/// @nodoc
mixin _$BroadcastDate {

/// Upstream broadcast edition identifier.
 String get id;/// Calendar broadcast date string (typically `YYYY-MM-DD`).
 String get date;
/// Create a copy of BroadcastDate
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BroadcastDateCopyWith<BroadcastDate> get copyWith => _$BroadcastDateCopyWithImpl<BroadcastDate>(this as BroadcastDate, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BroadcastDate&&(identical(other.id, id) || other.id == id)&&(identical(other.date, date) || other.date == date));
}


@override
int get hashCode => Object.hash(runtimeType,id,date);

@override
String toString() {
  return 'BroadcastDate(id: $id, date: $date)';
}


}

/// @nodoc
abstract mixin class $BroadcastDateCopyWith<$Res>  {
  factory $BroadcastDateCopyWith(BroadcastDate value, $Res Function(BroadcastDate) _then) = _$BroadcastDateCopyWithImpl;
@useResult
$Res call({
 String id, String date
});




}
/// @nodoc
class _$BroadcastDateCopyWithImpl<$Res>
    implements $BroadcastDateCopyWith<$Res> {
  _$BroadcastDateCopyWithImpl(this._self, this._then);

  final BroadcastDate _self;
  final $Res Function(BroadcastDate) _then;

/// Create a copy of BroadcastDate
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? date = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [BroadcastDate].
extension BroadcastDatePatterns on BroadcastDate {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BroadcastDate value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BroadcastDate() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BroadcastDate value)  $default,){
final _that = this;
switch (_that) {
case _BroadcastDate():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BroadcastDate value)?  $default,){
final _that = this;
switch (_that) {
case _BroadcastDate() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String date)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BroadcastDate() when $default != null:
return $default(_that.id,_that.date);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String date)  $default,) {final _that = this;
switch (_that) {
case _BroadcastDate():
return $default(_that.id,_that.date);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String date)?  $default,) {final _that = this;
switch (_that) {
case _BroadcastDate() when $default != null:
return $default(_that.id,_that.date);case _:
  return null;

}
}

}

/// @nodoc


class _BroadcastDate implements BroadcastDate {
  const _BroadcastDate({required this.id, required this.date});
  

/// Upstream broadcast edition identifier.
@override final  String id;
/// Calendar broadcast date string (typically `YYYY-MM-DD`).
@override final  String date;

/// Create a copy of BroadcastDate
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BroadcastDateCopyWith<_BroadcastDate> get copyWith => __$BroadcastDateCopyWithImpl<_BroadcastDate>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _BroadcastDate&&(identical(other.id, id) || other.id == id)&&(identical(other.date, date) || other.date == date));
}


@override
int get hashCode => Object.hash(runtimeType,id,date);

@override
String toString() {
  return 'BroadcastDate(id: $id, date: $date)';
}


}

/// @nodoc
abstract mixin class _$BroadcastDateCopyWith<$Res> implements $BroadcastDateCopyWith<$Res> {
  factory _$BroadcastDateCopyWith(_BroadcastDate value, $Res Function(_BroadcastDate) _then) = __$BroadcastDateCopyWithImpl;
@override @useResult
$Res call({
 String id, String date
});




}
/// @nodoc
class __$BroadcastDateCopyWithImpl<$Res>
    implements _$BroadcastDateCopyWith<$Res> {
  __$BroadcastDateCopyWithImpl(this._self, this._then);

  final _BroadcastDate _self;
  final $Res Function(_BroadcastDate) _then;

/// Create a copy of BroadcastDate
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? date = null,}) {
  return _then(_BroadcastDate(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$ProgrammeContent {

/// Upstream content identifier.
 String get id;/// Display title of the clip or episode.
 String get title;/// Validated cover image URL, or `null` when absent or rejected.
 String? get coverUrl;/// Validated primary (original-quality) MP4 stream URL, or `null` when unavailable.
 String? get videoUrl;/// Validated standard-definition MP4 stream URL, or `null` when unavailable.
 String? get standardVideoUrl;/// Upstream publication timestamp (`YYYY-MM-DD HH:mm:ss`), or `null` if omitted.
 String? get pubTime;/// Whether this entry has at least one trusted playable stream URL.
 bool get playable;
/// Create a copy of ProgrammeContent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProgrammeContentCopyWith<ProgrammeContent> get copyWith => _$ProgrammeContentCopyWithImpl<ProgrammeContent>(this as ProgrammeContent, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProgrammeContent&&(identical(other.id, id) || other.id == id)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.videoUrl, videoUrl) || other.videoUrl == videoUrl)&&(identical(other.standardVideoUrl, standardVideoUrl) || other.standardVideoUrl == standardVideoUrl)&&(identical(other.pubTime, pubTime) || other.pubTime == pubTime)&&(identical(other.playable, playable) || other.playable == playable));
}


@override
int get hashCode => Object.hash(runtimeType,id,title,coverUrl,videoUrl,standardVideoUrl,pubTime,playable);

@override
String toString() {
  return 'ProgrammeContent(id: $id, title: $title, coverUrl: $coverUrl, videoUrl: $videoUrl, standardVideoUrl: $standardVideoUrl, pubTime: $pubTime, playable: $playable)';
}


}

/// @nodoc
abstract mixin class $ProgrammeContentCopyWith<$Res>  {
  factory $ProgrammeContentCopyWith(ProgrammeContent value, $Res Function(ProgrammeContent) _then) = _$ProgrammeContentCopyWithImpl;
@useResult
$Res call({
 String id, String title, String? coverUrl, String? videoUrl, String? standardVideoUrl, String? pubTime, bool playable
});




}
/// @nodoc
class _$ProgrammeContentCopyWithImpl<$Res>
    implements $ProgrammeContentCopyWith<$Res> {
  _$ProgrammeContentCopyWithImpl(this._self, this._then);

  final ProgrammeContent _self;
  final $Res Function(ProgrammeContent) _then;

/// Create a copy of ProgrammeContent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? title = null,Object? coverUrl = freezed,Object? videoUrl = freezed,Object? standardVideoUrl = freezed,Object? pubTime = freezed,Object? playable = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,videoUrl: freezed == videoUrl ? _self.videoUrl : videoUrl // ignore: cast_nullable_to_non_nullable
as String?,standardVideoUrl: freezed == standardVideoUrl ? _self.standardVideoUrl : standardVideoUrl // ignore: cast_nullable_to_non_nullable
as String?,pubTime: freezed == pubTime ? _self.pubTime : pubTime // ignore: cast_nullable_to_non_nullable
as String?,playable: null == playable ? _self.playable : playable // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ProgrammeContent].
extension ProgrammeContentPatterns on ProgrammeContent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProgrammeContent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProgrammeContent() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProgrammeContent value)  $default,){
final _that = this;
switch (_that) {
case _ProgrammeContent():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProgrammeContent value)?  $default,){
final _that = this;
switch (_that) {
case _ProgrammeContent() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String title,  String? coverUrl,  String? videoUrl,  String? standardVideoUrl,  String? pubTime,  bool playable)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProgrammeContent() when $default != null:
return $default(_that.id,_that.title,_that.coverUrl,_that.videoUrl,_that.standardVideoUrl,_that.pubTime,_that.playable);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String title,  String? coverUrl,  String? videoUrl,  String? standardVideoUrl,  String? pubTime,  bool playable)  $default,) {final _that = this;
switch (_that) {
case _ProgrammeContent():
return $default(_that.id,_that.title,_that.coverUrl,_that.videoUrl,_that.standardVideoUrl,_that.pubTime,_that.playable);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String title,  String? coverUrl,  String? videoUrl,  String? standardVideoUrl,  String? pubTime,  bool playable)?  $default,) {final _that = this;
switch (_that) {
case _ProgrammeContent() when $default != null:
return $default(_that.id,_that.title,_that.coverUrl,_that.videoUrl,_that.standardVideoUrl,_that.pubTime,_that.playable);case _:
  return null;

}
}

}

/// @nodoc


class _ProgrammeContent implements ProgrammeContent {
  const _ProgrammeContent({required this.id, required this.title, required this.coverUrl, required this.videoUrl, required this.standardVideoUrl, required this.pubTime, required this.playable});
  

/// Upstream content identifier.
@override final  String id;
/// Display title of the clip or episode.
@override final  String title;
/// Validated cover image URL, or `null` when absent or rejected.
@override final  String? coverUrl;
/// Validated primary (original-quality) MP4 stream URL, or `null` when unavailable.
@override final  String? videoUrl;
/// Validated standard-definition MP4 stream URL, or `null` when unavailable.
@override final  String? standardVideoUrl;
/// Upstream publication timestamp (`YYYY-MM-DD HH:mm:ss`), or `null` if omitted.
@override final  String? pubTime;
/// Whether this entry has at least one trusted playable stream URL.
@override final  bool playable;

/// Create a copy of ProgrammeContent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProgrammeContentCopyWith<_ProgrammeContent> get copyWith => __$ProgrammeContentCopyWithImpl<_ProgrammeContent>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProgrammeContent&&(identical(other.id, id) || other.id == id)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.videoUrl, videoUrl) || other.videoUrl == videoUrl)&&(identical(other.standardVideoUrl, standardVideoUrl) || other.standardVideoUrl == standardVideoUrl)&&(identical(other.pubTime, pubTime) || other.pubTime == pubTime)&&(identical(other.playable, playable) || other.playable == playable));
}


@override
int get hashCode => Object.hash(runtimeType,id,title,coverUrl,videoUrl,standardVideoUrl,pubTime,playable);

@override
String toString() {
  return 'ProgrammeContent(id: $id, title: $title, coverUrl: $coverUrl, videoUrl: $videoUrl, standardVideoUrl: $standardVideoUrl, pubTime: $pubTime, playable: $playable)';
}


}

/// @nodoc
abstract mixin class _$ProgrammeContentCopyWith<$Res> implements $ProgrammeContentCopyWith<$Res> {
  factory _$ProgrammeContentCopyWith(_ProgrammeContent value, $Res Function(_ProgrammeContent) _then) = __$ProgrammeContentCopyWithImpl;
@override @useResult
$Res call({
 String id, String title, String? coverUrl, String? videoUrl, String? standardVideoUrl, String? pubTime, bool playable
});




}
/// @nodoc
class __$ProgrammeContentCopyWithImpl<$Res>
    implements _$ProgrammeContentCopyWith<$Res> {
  __$ProgrammeContentCopyWithImpl(this._self, this._then);

  final _ProgrammeContent _self;
  final $Res Function(_ProgrammeContent) _then;

/// Create a copy of ProgrammeContent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? title = null,Object? coverUrl = freezed,Object? videoUrl = freezed,Object? standardVideoUrl = freezed,Object? pubTime = freezed,Object? playable = null,}) {
  return _then(_ProgrammeContent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,videoUrl: freezed == videoUrl ? _self.videoUrl : videoUrl // ignore: cast_nullable_to_non_nullable
as String?,standardVideoUrl: freezed == standardVideoUrl ? _self.standardVideoUrl : standardVideoUrl // ignore: cast_nullable_to_non_nullable
as String?,pubTime: freezed == pubTime ? _self.pubTime : pubTime // ignore: cast_nullable_to_non_nullable
as String?,playable: null == playable ? _self.playable : playable // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$CachedEditionClip {

/// Identifier of the parent programme.
 String get programmeId;/// Display name of the parent programme.
 String get programmeName;/// Identifier of the broadcast edition containing [content].
 String get dateId;/// Calendar broadcast date (`YYYY-MM-DD`), or `null` when unknown.
 String? get broadcastDate;/// Normalized clip or episode entry.
 ProgrammeContent get content;
/// Create a copy of CachedEditionClip
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CachedEditionClipCopyWith<CachedEditionClip> get copyWith => _$CachedEditionClipCopyWithImpl<CachedEditionClip>(this as CachedEditionClip, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CachedEditionClip&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.content, content) || other.content == content));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,dateId,broadcastDate,content);

@override
String toString() {
  return 'CachedEditionClip(programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, content: $content)';
}


}

/// @nodoc
abstract mixin class $CachedEditionClipCopyWith<$Res>  {
  factory $CachedEditionClipCopyWith(CachedEditionClip value, $Res Function(CachedEditionClip) _then) = _$CachedEditionClipCopyWithImpl;
@useResult
$Res call({
 String programmeId, String programmeName, String dateId, String? broadcastDate, ProgrammeContent content
});


$ProgrammeContentCopyWith<$Res> get content;

}
/// @nodoc
class _$CachedEditionClipCopyWithImpl<$Res>
    implements $CachedEditionClipCopyWith<$Res> {
  _$CachedEditionClipCopyWithImpl(this._self, this._then);

  final CachedEditionClip _self;
  final $Res Function(CachedEditionClip) _then;

/// Create a copy of CachedEditionClip
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? content = null,}) {
  return _then(_self.copyWith(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,content: null == content ? _self.content : content // ignore: cast_nullable_to_non_nullable
as ProgrammeContent,
  ));
}
/// Create a copy of CachedEditionClip
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProgrammeContentCopyWith<$Res> get content {
  
  return $ProgrammeContentCopyWith<$Res>(_self.content, (value) {
    return _then(_self.copyWith(content: value));
  });
}
}


/// Adds pattern-matching-related methods to [CachedEditionClip].
extension CachedEditionClipPatterns on CachedEditionClip {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CachedEditionClip value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CachedEditionClip() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CachedEditionClip value)  $default,){
final _that = this;
switch (_that) {
case _CachedEditionClip():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CachedEditionClip value)?  $default,){
final _that = this;
switch (_that) {
case _CachedEditionClip() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  ProgrammeContent content)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CachedEditionClip() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.content);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  ProgrammeContent content)  $default,) {final _that = this;
switch (_that) {
case _CachedEditionClip():
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.content);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  ProgrammeContent content)?  $default,) {final _that = this;
switch (_that) {
case _CachedEditionClip() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.content);case _:
  return null;

}
}

}

/// @nodoc


class _CachedEditionClip implements CachedEditionClip {
  const _CachedEditionClip({required this.programmeId, required this.programmeName, required this.dateId, required this.broadcastDate, required this.content});
  

/// Identifier of the parent programme.
@override final  String programmeId;
/// Display name of the parent programme.
@override final  String programmeName;
/// Identifier of the broadcast edition containing [content].
@override final  String dateId;
/// Calendar broadcast date (`YYYY-MM-DD`), or `null` when unknown.
@override final  String? broadcastDate;
/// Normalized clip or episode entry.
@override final  ProgrammeContent content;

/// Create a copy of CachedEditionClip
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CachedEditionClipCopyWith<_CachedEditionClip> get copyWith => __$CachedEditionClipCopyWithImpl<_CachedEditionClip>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _CachedEditionClip&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.content, content) || other.content == content));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,dateId,broadcastDate,content);

@override
String toString() {
  return 'CachedEditionClip(programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, content: $content)';
}


}

/// @nodoc
abstract mixin class _$CachedEditionClipCopyWith<$Res> implements $CachedEditionClipCopyWith<$Res> {
  factory _$CachedEditionClipCopyWith(_CachedEditionClip value, $Res Function(_CachedEditionClip) _then) = __$CachedEditionClipCopyWithImpl;
@override @useResult
$Res call({
 String programmeId, String programmeName, String dateId, String? broadcastDate, ProgrammeContent content
});


@override $ProgrammeContentCopyWith<$Res> get content;

}
/// @nodoc
class __$CachedEditionClipCopyWithImpl<$Res>
    implements _$CachedEditionClipCopyWith<$Res> {
  __$CachedEditionClipCopyWithImpl(this._self, this._then);

  final _CachedEditionClip _self;
  final $Res Function(_CachedEditionClip) _then;

/// Create a copy of CachedEditionClip
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? content = null,}) {
  return _then(_CachedEditionClip(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,content: null == content ? _self.content : content // ignore: cast_nullable_to_non_nullable
as ProgrammeContent,
  ));
}

/// Create a copy of CachedEditionClip
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProgrammeContentCopyWith<$Res> get content {
  
  return $ProgrammeContentCopyWith<$Res>(_self.content, (value) {
    return _then(_self.copyWith(content: value));
  });
}
}

// dart format on
