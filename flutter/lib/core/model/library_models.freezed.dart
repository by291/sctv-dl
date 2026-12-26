// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'library_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$WatchHistoryEntry {

/// Identifier of the programme containing this video.
 String get programmeId;/// Display name of the programme at the time of playback.
 String get programmeName;/// Identifier of the broadcast edition containing this video.
 String get dateId;/// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
 String? get broadcastDate;/// Identifier of the watched clip or episode.
 String get contentId;/// Display title of the watched clip or episode.
 String get title;/// Validated cover image URL, or `null` when unavailable.
 String? get coverUrl;/// Last saved playback position in milliseconds.
 int get positionMs;/// Total video duration in milliseconds (`0` when unknown).
 int get durationMs;/// Unix epoch timestamp in milliseconds when playback progress was last updated.
 int get updatedAtEpochMs;
/// Create a copy of WatchHistoryEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WatchHistoryEntryCopyWith<WatchHistoryEntry> get copyWith => _$WatchHistoryEntryCopyWithImpl<WatchHistoryEntry>(this as WatchHistoryEntry, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WatchHistoryEntry&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.contentId, contentId) || other.contentId == contentId)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.positionMs, positionMs) || other.positionMs == positionMs)&&(identical(other.durationMs, durationMs) || other.durationMs == durationMs)&&(identical(other.updatedAtEpochMs, updatedAtEpochMs) || other.updatedAtEpochMs == updatedAtEpochMs));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,dateId,broadcastDate,contentId,title,coverUrl,positionMs,durationMs,updatedAtEpochMs);

@override
String toString() {
  return 'WatchHistoryEntry(programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, contentId: $contentId, title: $title, coverUrl: $coverUrl, positionMs: $positionMs, durationMs: $durationMs, updatedAtEpochMs: $updatedAtEpochMs)';
}


}

/// @nodoc
abstract mixin class $WatchHistoryEntryCopyWith<$Res>  {
  factory $WatchHistoryEntryCopyWith(WatchHistoryEntry value, $Res Function(WatchHistoryEntry) _then) = _$WatchHistoryEntryCopyWithImpl;
@useResult
$Res call({
 String programmeId, String programmeName, String dateId, String? broadcastDate, String contentId, String title, String? coverUrl, int positionMs, int durationMs, int updatedAtEpochMs
});




}
/// @nodoc
class _$WatchHistoryEntryCopyWithImpl<$Res>
    implements $WatchHistoryEntryCopyWith<$Res> {
  _$WatchHistoryEntryCopyWithImpl(this._self, this._then);

  final WatchHistoryEntry _self;
  final $Res Function(WatchHistoryEntry) _then;

/// Create a copy of WatchHistoryEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? contentId = null,Object? title = null,Object? coverUrl = freezed,Object? positionMs = null,Object? durationMs = null,Object? updatedAtEpochMs = null,}) {
  return _then(_self.copyWith(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,contentId: null == contentId ? _self.contentId : contentId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,positionMs: null == positionMs ? _self.positionMs : positionMs // ignore: cast_nullable_to_non_nullable
as int,durationMs: null == durationMs ? _self.durationMs : durationMs // ignore: cast_nullable_to_non_nullable
as int,updatedAtEpochMs: null == updatedAtEpochMs ? _self.updatedAtEpochMs : updatedAtEpochMs // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [WatchHistoryEntry].
extension WatchHistoryEntryPatterns on WatchHistoryEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WatchHistoryEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WatchHistoryEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WatchHistoryEntry value)  $default,){
final _that = this;
switch (_that) {
case _WatchHistoryEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WatchHistoryEntry value)?  $default,){
final _that = this;
switch (_that) {
case _WatchHistoryEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  int positionMs,  int durationMs,  int updatedAtEpochMs)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WatchHistoryEntry() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.positionMs,_that.durationMs,_that.updatedAtEpochMs);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  int positionMs,  int durationMs,  int updatedAtEpochMs)  $default,) {final _that = this;
switch (_that) {
case _WatchHistoryEntry():
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.positionMs,_that.durationMs,_that.updatedAtEpochMs);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  int positionMs,  int durationMs,  int updatedAtEpochMs)?  $default,) {final _that = this;
switch (_that) {
case _WatchHistoryEntry() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.positionMs,_that.durationMs,_that.updatedAtEpochMs);case _:
  return null;

}
}

}

/// @nodoc


class _WatchHistoryEntry implements WatchHistoryEntry {
  const _WatchHistoryEntry({required this.programmeId, required this.programmeName, required this.dateId, required this.broadcastDate, required this.contentId, required this.title, required this.coverUrl, required this.positionMs, required this.durationMs, required this.updatedAtEpochMs});
  

/// Identifier of the programme containing this video.
@override final  String programmeId;
/// Display name of the programme at the time of playback.
@override final  String programmeName;
/// Identifier of the broadcast edition containing this video.
@override final  String dateId;
/// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
@override final  String? broadcastDate;
/// Identifier of the watched clip or episode.
@override final  String contentId;
/// Display title of the watched clip or episode.
@override final  String title;
/// Validated cover image URL, or `null` when unavailable.
@override final  String? coverUrl;
/// Last saved playback position in milliseconds.
@override final  int positionMs;
/// Total video duration in milliseconds (`0` when unknown).
@override final  int durationMs;
/// Unix epoch timestamp in milliseconds when playback progress was last updated.
@override final  int updatedAtEpochMs;

/// Create a copy of WatchHistoryEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WatchHistoryEntryCopyWith<_WatchHistoryEntry> get copyWith => __$WatchHistoryEntryCopyWithImpl<_WatchHistoryEntry>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _WatchHistoryEntry&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.contentId, contentId) || other.contentId == contentId)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.positionMs, positionMs) || other.positionMs == positionMs)&&(identical(other.durationMs, durationMs) || other.durationMs == durationMs)&&(identical(other.updatedAtEpochMs, updatedAtEpochMs) || other.updatedAtEpochMs == updatedAtEpochMs));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,dateId,broadcastDate,contentId,title,coverUrl,positionMs,durationMs,updatedAtEpochMs);

@override
String toString() {
  return 'WatchHistoryEntry(programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, contentId: $contentId, title: $title, coverUrl: $coverUrl, positionMs: $positionMs, durationMs: $durationMs, updatedAtEpochMs: $updatedAtEpochMs)';
}


}

/// @nodoc
abstract mixin class _$WatchHistoryEntryCopyWith<$Res> implements $WatchHistoryEntryCopyWith<$Res> {
  factory _$WatchHistoryEntryCopyWith(_WatchHistoryEntry value, $Res Function(_WatchHistoryEntry) _then) = __$WatchHistoryEntryCopyWithImpl;
@override @useResult
$Res call({
 String programmeId, String programmeName, String dateId, String? broadcastDate, String contentId, String title, String? coverUrl, int positionMs, int durationMs, int updatedAtEpochMs
});




}
/// @nodoc
class __$WatchHistoryEntryCopyWithImpl<$Res>
    implements _$WatchHistoryEntryCopyWith<$Res> {
  __$WatchHistoryEntryCopyWithImpl(this._self, this._then);

  final _WatchHistoryEntry _self;
  final $Res Function(_WatchHistoryEntry) _then;

/// Create a copy of WatchHistoryEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? contentId = null,Object? title = null,Object? coverUrl = freezed,Object? positionMs = null,Object? durationMs = null,Object? updatedAtEpochMs = null,}) {
  return _then(_WatchHistoryEntry(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,contentId: null == contentId ? _self.contentId : contentId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,positionMs: null == positionMs ? _self.positionMs : positionMs // ignore: cast_nullable_to_non_nullable
as int,durationMs: null == durationMs ? _self.durationMs : durationMs // ignore: cast_nullable_to_non_nullable
as int,updatedAtEpochMs: null == updatedAtEpochMs ? _self.updatedAtEpochMs : updatedAtEpochMs // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc
mixin _$SavedVideoEntry {

/// Identifier of the programme containing this video.
 String get programmeId;/// Display name of the programme when bookmarked.
 String get programmeName;/// Identifier of the broadcast edition containing this video.
 String get dateId;/// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
 String? get broadcastDate;/// Identifier of the bookmarked clip or episode.
 String get contentId;/// Display title of the bookmarked clip or episode.
 String get title;/// Validated cover image URL, or `null` when unavailable.
 String? get coverUrl;/// Unix epoch timestamp in milliseconds when the bookmark was created.
 int get savedAtEpochMs;
/// Create a copy of SavedVideoEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SavedVideoEntryCopyWith<SavedVideoEntry> get copyWith => _$SavedVideoEntryCopyWithImpl<SavedVideoEntry>(this as SavedVideoEntry, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SavedVideoEntry&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.contentId, contentId) || other.contentId == contentId)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.savedAtEpochMs, savedAtEpochMs) || other.savedAtEpochMs == savedAtEpochMs));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,dateId,broadcastDate,contentId,title,coverUrl,savedAtEpochMs);

@override
String toString() {
  return 'SavedVideoEntry(programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, contentId: $contentId, title: $title, coverUrl: $coverUrl, savedAtEpochMs: $savedAtEpochMs)';
}


}

/// @nodoc
abstract mixin class $SavedVideoEntryCopyWith<$Res>  {
  factory $SavedVideoEntryCopyWith(SavedVideoEntry value, $Res Function(SavedVideoEntry) _then) = _$SavedVideoEntryCopyWithImpl;
@useResult
$Res call({
 String programmeId, String programmeName, String dateId, String? broadcastDate, String contentId, String title, String? coverUrl, int savedAtEpochMs
});




}
/// @nodoc
class _$SavedVideoEntryCopyWithImpl<$Res>
    implements $SavedVideoEntryCopyWith<$Res> {
  _$SavedVideoEntryCopyWithImpl(this._self, this._then);

  final SavedVideoEntry _self;
  final $Res Function(SavedVideoEntry) _then;

/// Create a copy of SavedVideoEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? contentId = null,Object? title = null,Object? coverUrl = freezed,Object? savedAtEpochMs = null,}) {
  return _then(_self.copyWith(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,contentId: null == contentId ? _self.contentId : contentId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,savedAtEpochMs: null == savedAtEpochMs ? _self.savedAtEpochMs : savedAtEpochMs // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [SavedVideoEntry].
extension SavedVideoEntryPatterns on SavedVideoEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SavedVideoEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SavedVideoEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SavedVideoEntry value)  $default,){
final _that = this;
switch (_that) {
case _SavedVideoEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SavedVideoEntry value)?  $default,){
final _that = this;
switch (_that) {
case _SavedVideoEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  int savedAtEpochMs)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SavedVideoEntry() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.savedAtEpochMs);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  int savedAtEpochMs)  $default,) {final _that = this;
switch (_that) {
case _SavedVideoEntry():
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.savedAtEpochMs);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  int savedAtEpochMs)?  $default,) {final _that = this;
switch (_that) {
case _SavedVideoEntry() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.savedAtEpochMs);case _:
  return null;

}
}

}

/// @nodoc


class _SavedVideoEntry implements SavedVideoEntry {
  const _SavedVideoEntry({required this.programmeId, required this.programmeName, required this.dateId, required this.broadcastDate, required this.contentId, required this.title, required this.coverUrl, required this.savedAtEpochMs});
  

/// Identifier of the programme containing this video.
@override final  String programmeId;
/// Display name of the programme when bookmarked.
@override final  String programmeName;
/// Identifier of the broadcast edition containing this video.
@override final  String dateId;
/// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
@override final  String? broadcastDate;
/// Identifier of the bookmarked clip or episode.
@override final  String contentId;
/// Display title of the bookmarked clip or episode.
@override final  String title;
/// Validated cover image URL, or `null` when unavailable.
@override final  String? coverUrl;
/// Unix epoch timestamp in milliseconds when the bookmark was created.
@override final  int savedAtEpochMs;

/// Create a copy of SavedVideoEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SavedVideoEntryCopyWith<_SavedVideoEntry> get copyWith => __$SavedVideoEntryCopyWithImpl<_SavedVideoEntry>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _SavedVideoEntry&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.contentId, contentId) || other.contentId == contentId)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.savedAtEpochMs, savedAtEpochMs) || other.savedAtEpochMs == savedAtEpochMs));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,dateId,broadcastDate,contentId,title,coverUrl,savedAtEpochMs);

@override
String toString() {
  return 'SavedVideoEntry(programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, contentId: $contentId, title: $title, coverUrl: $coverUrl, savedAtEpochMs: $savedAtEpochMs)';
}


}

/// @nodoc
abstract mixin class _$SavedVideoEntryCopyWith<$Res> implements $SavedVideoEntryCopyWith<$Res> {
  factory _$SavedVideoEntryCopyWith(_SavedVideoEntry value, $Res Function(_SavedVideoEntry) _then) = __$SavedVideoEntryCopyWithImpl;
@override @useResult
$Res call({
 String programmeId, String programmeName, String dateId, String? broadcastDate, String contentId, String title, String? coverUrl, int savedAtEpochMs
});




}
/// @nodoc
class __$SavedVideoEntryCopyWithImpl<$Res>
    implements _$SavedVideoEntryCopyWith<$Res> {
  __$SavedVideoEntryCopyWithImpl(this._self, this._then);

  final _SavedVideoEntry _self;
  final $Res Function(_SavedVideoEntry) _then;

/// Create a copy of SavedVideoEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? contentId = null,Object? title = null,Object? coverUrl = freezed,Object? savedAtEpochMs = null,}) {
  return _then(_SavedVideoEntry(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,contentId: null == contentId ? _self.contentId : contentId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,savedAtEpochMs: null == savedAtEpochMs ? _self.savedAtEpochMs : savedAtEpochMs // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc
mixin _$DownloadTaskRecord {

/// Identifier of the video content being downloaded (primary key).
 String get contentId;/// Identifier of the parent programme.
 String get programmeId;/// Display name of the parent programme.
 String get programmeName;/// Identifier of the broadcast edition.
 String get dateId;/// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
 String? get broadcastDate;/// Display title of the video.
 String get title;/// Validated cover image URL, or `null` when unavailable.
 String? get coverUrl;/// Validated upstream media URL selected for this task.
 String get sourceUrl;/// Human-readable quality label (for example, `原画` or `标清`).
 String get qualityLabel;/// UTF-8 byte-bounded `.mp4` filename produced by `sanitizeVideoFilename`.
 String get sanitizedFilename;/// Current lifecycle state of this download task.
 DownloadStatus get status;/// Bytes transferred so far.
 int get downloadedBytes;/// Expected total file size in bytes, or `-1` while unknown.
 int get totalBytes;/// Instantaneous transfer speed in bytes per second.
 int get speedBytesPerSec;/// App-private staging or local readable file path, or `null` if unset.
 String? get localFilePath;/// Exported public storage URI/path (`Movies/SCTV/...` or `Documents/SCTV/...`).
 String? get sharedStoragePath;/// Localized failure detail when [status] is [DownloadStatus.failed].
 String? get errorMessage;/// Unix epoch timestamp in milliseconds when the task was created.
 int get createdAtEpochMs;/// Unix epoch timestamp in milliseconds when the task was last updated.
 int get updatedAtEpochMs;
/// Create a copy of DownloadTaskRecord
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DownloadTaskRecordCopyWith<DownloadTaskRecord> get copyWith => _$DownloadTaskRecordCopyWithImpl<DownloadTaskRecord>(this as DownloadTaskRecord, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DownloadTaskRecord&&(identical(other.contentId, contentId) || other.contentId == contentId)&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.sourceUrl, sourceUrl) || other.sourceUrl == sourceUrl)&&(identical(other.qualityLabel, qualityLabel) || other.qualityLabel == qualityLabel)&&(identical(other.sanitizedFilename, sanitizedFilename) || other.sanitizedFilename == sanitizedFilename)&&(identical(other.status, status) || other.status == status)&&(identical(other.downloadedBytes, downloadedBytes) || other.downloadedBytes == downloadedBytes)&&(identical(other.totalBytes, totalBytes) || other.totalBytes == totalBytes)&&(identical(other.speedBytesPerSec, speedBytesPerSec) || other.speedBytesPerSec == speedBytesPerSec)&&(identical(other.localFilePath, localFilePath) || other.localFilePath == localFilePath)&&(identical(other.sharedStoragePath, sharedStoragePath) || other.sharedStoragePath == sharedStoragePath)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.createdAtEpochMs, createdAtEpochMs) || other.createdAtEpochMs == createdAtEpochMs)&&(identical(other.updatedAtEpochMs, updatedAtEpochMs) || other.updatedAtEpochMs == updatedAtEpochMs));
}


@override
int get hashCode => Object.hashAll([runtimeType,contentId,programmeId,programmeName,dateId,broadcastDate,title,coverUrl,sourceUrl,qualityLabel,sanitizedFilename,status,downloadedBytes,totalBytes,speedBytesPerSec,localFilePath,sharedStoragePath,errorMessage,createdAtEpochMs,updatedAtEpochMs]);

@override
String toString() {
  return 'DownloadTaskRecord(contentId: $contentId, programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, title: $title, coverUrl: $coverUrl, sourceUrl: $sourceUrl, qualityLabel: $qualityLabel, sanitizedFilename: $sanitizedFilename, status: $status, downloadedBytes: $downloadedBytes, totalBytes: $totalBytes, speedBytesPerSec: $speedBytesPerSec, localFilePath: $localFilePath, sharedStoragePath: $sharedStoragePath, errorMessage: $errorMessage, createdAtEpochMs: $createdAtEpochMs, updatedAtEpochMs: $updatedAtEpochMs)';
}


}

/// @nodoc
abstract mixin class $DownloadTaskRecordCopyWith<$Res>  {
  factory $DownloadTaskRecordCopyWith(DownloadTaskRecord value, $Res Function(DownloadTaskRecord) _then) = _$DownloadTaskRecordCopyWithImpl;
@useResult
$Res call({
 String contentId, String programmeId, String programmeName, String dateId, String? broadcastDate, String title, String? coverUrl, String sourceUrl, String qualityLabel, String sanitizedFilename, DownloadStatus status, int downloadedBytes, int totalBytes, int speedBytesPerSec, String? localFilePath, String? sharedStoragePath, String? errorMessage, int createdAtEpochMs, int updatedAtEpochMs
});




}
/// @nodoc
class _$DownloadTaskRecordCopyWithImpl<$Res>
    implements $DownloadTaskRecordCopyWith<$Res> {
  _$DownloadTaskRecordCopyWithImpl(this._self, this._then);

  final DownloadTaskRecord _self;
  final $Res Function(DownloadTaskRecord) _then;

/// Create a copy of DownloadTaskRecord
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? contentId = null,Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? title = null,Object? coverUrl = freezed,Object? sourceUrl = null,Object? qualityLabel = null,Object? sanitizedFilename = null,Object? status = null,Object? downloadedBytes = null,Object? totalBytes = null,Object? speedBytesPerSec = null,Object? localFilePath = freezed,Object? sharedStoragePath = freezed,Object? errorMessage = freezed,Object? createdAtEpochMs = null,Object? updatedAtEpochMs = null,}) {
  return _then(_self.copyWith(
contentId: null == contentId ? _self.contentId : contentId // ignore: cast_nullable_to_non_nullable
as String,programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,sourceUrl: null == sourceUrl ? _self.sourceUrl : sourceUrl // ignore: cast_nullable_to_non_nullable
as String,qualityLabel: null == qualityLabel ? _self.qualityLabel : qualityLabel // ignore: cast_nullable_to_non_nullable
as String,sanitizedFilename: null == sanitizedFilename ? _self.sanitizedFilename : sanitizedFilename // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as DownloadStatus,downloadedBytes: null == downloadedBytes ? _self.downloadedBytes : downloadedBytes // ignore: cast_nullable_to_non_nullable
as int,totalBytes: null == totalBytes ? _self.totalBytes : totalBytes // ignore: cast_nullable_to_non_nullable
as int,speedBytesPerSec: null == speedBytesPerSec ? _self.speedBytesPerSec : speedBytesPerSec // ignore: cast_nullable_to_non_nullable
as int,localFilePath: freezed == localFilePath ? _self.localFilePath : localFilePath // ignore: cast_nullable_to_non_nullable
as String?,sharedStoragePath: freezed == sharedStoragePath ? _self.sharedStoragePath : sharedStoragePath // ignore: cast_nullable_to_non_nullable
as String?,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,createdAtEpochMs: null == createdAtEpochMs ? _self.createdAtEpochMs : createdAtEpochMs // ignore: cast_nullable_to_non_nullable
as int,updatedAtEpochMs: null == updatedAtEpochMs ? _self.updatedAtEpochMs : updatedAtEpochMs // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [DownloadTaskRecord].
extension DownloadTaskRecordPatterns on DownloadTaskRecord {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DownloadTaskRecord value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DownloadTaskRecord() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DownloadTaskRecord value)  $default,){
final _that = this;
switch (_that) {
case _DownloadTaskRecord():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DownloadTaskRecord value)?  $default,){
final _that = this;
switch (_that) {
case _DownloadTaskRecord() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String contentId,  String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String title,  String? coverUrl,  String sourceUrl,  String qualityLabel,  String sanitizedFilename,  DownloadStatus status,  int downloadedBytes,  int totalBytes,  int speedBytesPerSec,  String? localFilePath,  String? sharedStoragePath,  String? errorMessage,  int createdAtEpochMs,  int updatedAtEpochMs)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DownloadTaskRecord() when $default != null:
return $default(_that.contentId,_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.title,_that.coverUrl,_that.sourceUrl,_that.qualityLabel,_that.sanitizedFilename,_that.status,_that.downloadedBytes,_that.totalBytes,_that.speedBytesPerSec,_that.localFilePath,_that.sharedStoragePath,_that.errorMessage,_that.createdAtEpochMs,_that.updatedAtEpochMs);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String contentId,  String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String title,  String? coverUrl,  String sourceUrl,  String qualityLabel,  String sanitizedFilename,  DownloadStatus status,  int downloadedBytes,  int totalBytes,  int speedBytesPerSec,  String? localFilePath,  String? sharedStoragePath,  String? errorMessage,  int createdAtEpochMs,  int updatedAtEpochMs)  $default,) {final _that = this;
switch (_that) {
case _DownloadTaskRecord():
return $default(_that.contentId,_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.title,_that.coverUrl,_that.sourceUrl,_that.qualityLabel,_that.sanitizedFilename,_that.status,_that.downloadedBytes,_that.totalBytes,_that.speedBytesPerSec,_that.localFilePath,_that.sharedStoragePath,_that.errorMessage,_that.createdAtEpochMs,_that.updatedAtEpochMs);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String contentId,  String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String title,  String? coverUrl,  String sourceUrl,  String qualityLabel,  String sanitizedFilename,  DownloadStatus status,  int downloadedBytes,  int totalBytes,  int speedBytesPerSec,  String? localFilePath,  String? sharedStoragePath,  String? errorMessage,  int createdAtEpochMs,  int updatedAtEpochMs)?  $default,) {final _that = this;
switch (_that) {
case _DownloadTaskRecord() when $default != null:
return $default(_that.contentId,_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.title,_that.coverUrl,_that.sourceUrl,_that.qualityLabel,_that.sanitizedFilename,_that.status,_that.downloadedBytes,_that.totalBytes,_that.speedBytesPerSec,_that.localFilePath,_that.sharedStoragePath,_that.errorMessage,_that.createdAtEpochMs,_that.updatedAtEpochMs);case _:
  return null;

}
}

}

/// @nodoc


class _DownloadTaskRecord implements DownloadTaskRecord {
  const _DownloadTaskRecord({required this.contentId, required this.programmeId, required this.programmeName, required this.dateId, required this.broadcastDate, required this.title, required this.coverUrl, required this.sourceUrl, required this.qualityLabel, required this.sanitizedFilename, required this.status, this.downloadedBytes = 0, this.totalBytes = -1, this.speedBytesPerSec = 0, this.localFilePath, this.sharedStoragePath, this.errorMessage, this.createdAtEpochMs = 0, this.updatedAtEpochMs = 0});
  

/// Identifier of the video content being downloaded (primary key).
@override final  String contentId;
/// Identifier of the parent programme.
@override final  String programmeId;
/// Display name of the parent programme.
@override final  String programmeName;
/// Identifier of the broadcast edition.
@override final  String dateId;
/// Calendar broadcast date string (`YYYY-MM-DD`), or `null` if unknown.
@override final  String? broadcastDate;
/// Display title of the video.
@override final  String title;
/// Validated cover image URL, or `null` when unavailable.
@override final  String? coverUrl;
/// Validated upstream media URL selected for this task.
@override final  String sourceUrl;
/// Human-readable quality label (for example, `原画` or `标清`).
@override final  String qualityLabel;
/// UTF-8 byte-bounded `.mp4` filename produced by `sanitizeVideoFilename`.
@override final  String sanitizedFilename;
/// Current lifecycle state of this download task.
@override final  DownloadStatus status;
/// Bytes transferred so far.
@override@JsonKey() final  int downloadedBytes;
/// Expected total file size in bytes, or `-1` while unknown.
@override@JsonKey() final  int totalBytes;
/// Instantaneous transfer speed in bytes per second.
@override@JsonKey() final  int speedBytesPerSec;
/// App-private staging or local readable file path, or `null` if unset.
@override final  String? localFilePath;
/// Exported public storage URI/path (`Movies/SCTV/...` or `Documents/SCTV/...`).
@override final  String? sharedStoragePath;
/// Localized failure detail when [status] is [DownloadStatus.failed].
@override final  String? errorMessage;
/// Unix epoch timestamp in milliseconds when the task was created.
@override@JsonKey() final  int createdAtEpochMs;
/// Unix epoch timestamp in milliseconds when the task was last updated.
@override@JsonKey() final  int updatedAtEpochMs;

/// Create a copy of DownloadTaskRecord
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DownloadTaskRecordCopyWith<_DownloadTaskRecord> get copyWith => __$DownloadTaskRecordCopyWithImpl<_DownloadTaskRecord>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _DownloadTaskRecord&&(identical(other.contentId, contentId) || other.contentId == contentId)&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.sourceUrl, sourceUrl) || other.sourceUrl == sourceUrl)&&(identical(other.qualityLabel, qualityLabel) || other.qualityLabel == qualityLabel)&&(identical(other.sanitizedFilename, sanitizedFilename) || other.sanitizedFilename == sanitizedFilename)&&(identical(other.status, status) || other.status == status)&&(identical(other.downloadedBytes, downloadedBytes) || other.downloadedBytes == downloadedBytes)&&(identical(other.totalBytes, totalBytes) || other.totalBytes == totalBytes)&&(identical(other.speedBytesPerSec, speedBytesPerSec) || other.speedBytesPerSec == speedBytesPerSec)&&(identical(other.localFilePath, localFilePath) || other.localFilePath == localFilePath)&&(identical(other.sharedStoragePath, sharedStoragePath) || other.sharedStoragePath == sharedStoragePath)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.createdAtEpochMs, createdAtEpochMs) || other.createdAtEpochMs == createdAtEpochMs)&&(identical(other.updatedAtEpochMs, updatedAtEpochMs) || other.updatedAtEpochMs == updatedAtEpochMs));
}


@override
int get hashCode => Object.hashAll([runtimeType,contentId,programmeId,programmeName,dateId,broadcastDate,title,coverUrl,sourceUrl,qualityLabel,sanitizedFilename,status,downloadedBytes,totalBytes,speedBytesPerSec,localFilePath,sharedStoragePath,errorMessage,createdAtEpochMs,updatedAtEpochMs]);

@override
String toString() {
  return 'DownloadTaskRecord(contentId: $contentId, programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, title: $title, coverUrl: $coverUrl, sourceUrl: $sourceUrl, qualityLabel: $qualityLabel, sanitizedFilename: $sanitizedFilename, status: $status, downloadedBytes: $downloadedBytes, totalBytes: $totalBytes, speedBytesPerSec: $speedBytesPerSec, localFilePath: $localFilePath, sharedStoragePath: $sharedStoragePath, errorMessage: $errorMessage, createdAtEpochMs: $createdAtEpochMs, updatedAtEpochMs: $updatedAtEpochMs)';
}


}

/// @nodoc
abstract mixin class _$DownloadTaskRecordCopyWith<$Res> implements $DownloadTaskRecordCopyWith<$Res> {
  factory _$DownloadTaskRecordCopyWith(_DownloadTaskRecord value, $Res Function(_DownloadTaskRecord) _then) = __$DownloadTaskRecordCopyWithImpl;
@override @useResult
$Res call({
 String contentId, String programmeId, String programmeName, String dateId, String? broadcastDate, String title, String? coverUrl, String sourceUrl, String qualityLabel, String sanitizedFilename, DownloadStatus status, int downloadedBytes, int totalBytes, int speedBytesPerSec, String? localFilePath, String? sharedStoragePath, String? errorMessage, int createdAtEpochMs, int updatedAtEpochMs
});




}
/// @nodoc
class __$DownloadTaskRecordCopyWithImpl<$Res>
    implements _$DownloadTaskRecordCopyWith<$Res> {
  __$DownloadTaskRecordCopyWithImpl(this._self, this._then);

  final _DownloadTaskRecord _self;
  final $Res Function(_DownloadTaskRecord) _then;

/// Create a copy of DownloadTaskRecord
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? contentId = null,Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? title = null,Object? coverUrl = freezed,Object? sourceUrl = null,Object? qualityLabel = null,Object? sanitizedFilename = null,Object? status = null,Object? downloadedBytes = null,Object? totalBytes = null,Object? speedBytesPerSec = null,Object? localFilePath = freezed,Object? sharedStoragePath = freezed,Object? errorMessage = freezed,Object? createdAtEpochMs = null,Object? updatedAtEpochMs = null,}) {
  return _then(_DownloadTaskRecord(
contentId: null == contentId ? _self.contentId : contentId // ignore: cast_nullable_to_non_nullable
as String,programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,sourceUrl: null == sourceUrl ? _self.sourceUrl : sourceUrl // ignore: cast_nullable_to_non_nullable
as String,qualityLabel: null == qualityLabel ? _self.qualityLabel : qualityLabel // ignore: cast_nullable_to_non_nullable
as String,sanitizedFilename: null == sanitizedFilename ? _self.sanitizedFilename : sanitizedFilename // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as DownloadStatus,downloadedBytes: null == downloadedBytes ? _self.downloadedBytes : downloadedBytes // ignore: cast_nullable_to_non_nullable
as int,totalBytes: null == totalBytes ? _self.totalBytes : totalBytes // ignore: cast_nullable_to_non_nullable
as int,speedBytesPerSec: null == speedBytesPerSec ? _self.speedBytesPerSec : speedBytesPerSec // ignore: cast_nullable_to_non_nullable
as int,localFilePath: freezed == localFilePath ? _self.localFilePath : localFilePath // ignore: cast_nullable_to_non_nullable
as String?,sharedStoragePath: freezed == sharedStoragePath ? _self.sharedStoragePath : sharedStoragePath // ignore: cast_nullable_to_non_nullable
as String?,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,createdAtEpochMs: null == createdAtEpochMs ? _self.createdAtEpochMs : createdAtEpochMs // ignore: cast_nullable_to_non_nullable
as int,updatedAtEpochMs: null == updatedAtEpochMs ? _self.updatedAtEpochMs : updatedAtEpochMs // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
