// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'home_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$SpotlightEntry implements DiagnosticableTreeMixin {

/// Parent programme identifier (preserved as String for Snowflake IDs).
 String get programmeId;/// Parent programme display name.
 String get programmeName;/// Validated cover image URL (prefers latest clip artwork over programme cover).
 String? get coverUrl;/// Latest broadcast edition identifier, when hydrated.
 String? get dateId;/// Latest broadcast calendar date (`YYYY-MM-DD`), when hydrated.
 String? get broadcastDate;/// Latest playable clip identifier, when hydrated.
 String? get videoId;/// Headline shown on the spotlight card (latest clip title or programme name).
 String get headline;/// Whether the parent programme is currently pinned by the user.
 bool get isPinned;
/// Create a copy of SpotlightEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SpotlightEntryCopyWith<SpotlightEntry> get copyWith => _$SpotlightEntryCopyWithImpl<SpotlightEntry>(this as SpotlightEntry, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  properties
    ..add(DiagnosticsProperty('type', 'SpotlightEntry'))
    ..add(DiagnosticsProperty('programmeId', programmeId))..add(DiagnosticsProperty('programmeName', programmeName))..add(DiagnosticsProperty('coverUrl', coverUrl))..add(DiagnosticsProperty('dateId', dateId))..add(DiagnosticsProperty('broadcastDate', broadcastDate))..add(DiagnosticsProperty('videoId', videoId))..add(DiagnosticsProperty('headline', headline))..add(DiagnosticsProperty('isPinned', isPinned));
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SpotlightEntry&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.videoId, videoId) || other.videoId == videoId)&&(identical(other.headline, headline) || other.headline == headline)&&(identical(other.isPinned, isPinned) || other.isPinned == isPinned));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,coverUrl,dateId,broadcastDate,videoId,headline,isPinned);

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  return 'SpotlightEntry(programmeId: $programmeId, programmeName: $programmeName, coverUrl: $coverUrl, dateId: $dateId, broadcastDate: $broadcastDate, videoId: $videoId, headline: $headline, isPinned: $isPinned)';
}


}

/// @nodoc
abstract mixin class $SpotlightEntryCopyWith<$Res>  {
  factory $SpotlightEntryCopyWith(SpotlightEntry value, $Res Function(SpotlightEntry) _then) = _$SpotlightEntryCopyWithImpl;
@useResult
$Res call({
 String programmeId, String programmeName, String? coverUrl, String? dateId, String? broadcastDate, String? videoId, String headline, bool isPinned
});




}
/// @nodoc
class _$SpotlightEntryCopyWithImpl<$Res>
    implements $SpotlightEntryCopyWith<$Res> {
  _$SpotlightEntryCopyWithImpl(this._self, this._then);

  final SpotlightEntry _self;
  final $Res Function(SpotlightEntry) _then;

/// Create a copy of SpotlightEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? programmeId = null,Object? programmeName = null,Object? coverUrl = freezed,Object? dateId = freezed,Object? broadcastDate = freezed,Object? videoId = freezed,Object? headline = null,Object? isPinned = null,}) {
  return _then(_self.copyWith(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,dateId: freezed == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String?,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,videoId: freezed == videoId ? _self.videoId : videoId // ignore: cast_nullable_to_non_nullable
as String?,headline: null == headline ? _self.headline : headline // ignore: cast_nullable_to_non_nullable
as String,isPinned: null == isPinned ? _self.isPinned : isPinned // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [SpotlightEntry].
extension SpotlightEntryPatterns on SpotlightEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SpotlightEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SpotlightEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SpotlightEntry value)  $default,){
final _that = this;
switch (_that) {
case _SpotlightEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SpotlightEntry value)?  $default,){
final _that = this;
switch (_that) {
case _SpotlightEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String? coverUrl,  String? dateId,  String? broadcastDate,  String? videoId,  String headline,  bool isPinned)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SpotlightEntry() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.coverUrl,_that.dateId,_that.broadcastDate,_that.videoId,_that.headline,_that.isPinned);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String? coverUrl,  String? dateId,  String? broadcastDate,  String? videoId,  String headline,  bool isPinned)  $default,) {final _that = this;
switch (_that) {
case _SpotlightEntry():
return $default(_that.programmeId,_that.programmeName,_that.coverUrl,_that.dateId,_that.broadcastDate,_that.videoId,_that.headline,_that.isPinned);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String programmeId,  String programmeName,  String? coverUrl,  String? dateId,  String? broadcastDate,  String? videoId,  String headline,  bool isPinned)?  $default,) {final _that = this;
switch (_that) {
case _SpotlightEntry() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.coverUrl,_that.dateId,_that.broadcastDate,_that.videoId,_that.headline,_that.isPinned);case _:
  return null;

}
}

}

/// @nodoc


class _SpotlightEntry with DiagnosticableTreeMixin implements SpotlightEntry {
  const _SpotlightEntry({required this.programmeId, required this.programmeName, required this.coverUrl, required this.dateId, required this.broadcastDate, required this.videoId, required this.headline, required this.isPinned});
  

/// Parent programme identifier (preserved as String for Snowflake IDs).
@override final  String programmeId;
/// Parent programme display name.
@override final  String programmeName;
/// Validated cover image URL (prefers latest clip artwork over programme cover).
@override final  String? coverUrl;
/// Latest broadcast edition identifier, when hydrated.
@override final  String? dateId;
/// Latest broadcast calendar date (`YYYY-MM-DD`), when hydrated.
@override final  String? broadcastDate;
/// Latest playable clip identifier, when hydrated.
@override final  String? videoId;
/// Headline shown on the spotlight card (latest clip title or programme name).
@override final  String headline;
/// Whether the parent programme is currently pinned by the user.
@override final  bool isPinned;

/// Create a copy of SpotlightEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SpotlightEntryCopyWith<_SpotlightEntry> get copyWith => __$SpotlightEntryCopyWithImpl<_SpotlightEntry>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  properties
    ..add(DiagnosticsProperty('type', 'SpotlightEntry'))
    ..add(DiagnosticsProperty('programmeId', programmeId))..add(DiagnosticsProperty('programmeName', programmeName))..add(DiagnosticsProperty('coverUrl', coverUrl))..add(DiagnosticsProperty('dateId', dateId))..add(DiagnosticsProperty('broadcastDate', broadcastDate))..add(DiagnosticsProperty('videoId', videoId))..add(DiagnosticsProperty('headline', headline))..add(DiagnosticsProperty('isPinned', isPinned));
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _SpotlightEntry&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.videoId, videoId) || other.videoId == videoId)&&(identical(other.headline, headline) || other.headline == headline)&&(identical(other.isPinned, isPinned) || other.isPinned == isPinned));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,coverUrl,dateId,broadcastDate,videoId,headline,isPinned);

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  return 'SpotlightEntry(programmeId: $programmeId, programmeName: $programmeName, coverUrl: $coverUrl, dateId: $dateId, broadcastDate: $broadcastDate, videoId: $videoId, headline: $headline, isPinned: $isPinned)';
}


}

/// @nodoc
abstract mixin class _$SpotlightEntryCopyWith<$Res> implements $SpotlightEntryCopyWith<$Res> {
  factory _$SpotlightEntryCopyWith(_SpotlightEntry value, $Res Function(_SpotlightEntry) _then) = __$SpotlightEntryCopyWithImpl;
@override @useResult
$Res call({
 String programmeId, String programmeName, String? coverUrl, String? dateId, String? broadcastDate, String? videoId, String headline, bool isPinned
});




}
/// @nodoc
class __$SpotlightEntryCopyWithImpl<$Res>
    implements _$SpotlightEntryCopyWith<$Res> {
  __$SpotlightEntryCopyWithImpl(this._self, this._then);

  final _SpotlightEntry _self;
  final $Res Function(_SpotlightEntry) _then;

/// Create a copy of SpotlightEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? programmeId = null,Object? programmeName = null,Object? coverUrl = freezed,Object? dateId = freezed,Object? broadcastDate = freezed,Object? videoId = freezed,Object? headline = null,Object? isPinned = null,}) {
  return _then(_SpotlightEntry(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,dateId: freezed == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String?,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,videoId: freezed == videoId ? _self.videoId : videoId // ignore: cast_nullable_to_non_nullable
as String?,headline: null == headline ? _self.headline : headline // ignore: cast_nullable_to_non_nullable
as String,isPinned: null == isPinned ? _self.isPinned : isPinned // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$HomeState implements DiagnosticableTreeMixin {

/// True while the initial catalogue request has not yet completed.
 bool get isLoading;/// True while a pull-to-refresh or retry is executing over existing content.
 bool get isRefreshing;/// Localized failure message shown only when no cached programmes exist.
 String? get errorMessage;/// Raw programme catalogue returned by upstream.
 List<Programme> get programmes;/// Ordered list of pinned programme identifiers from user preferences.
 List<String> get pinnedProgrammeIds;/// Spotlight entries ordered pinned-first and supplemented up to 5 items.
 List<SpotlightEntry> get spotlightEntries;
/// Create a copy of HomeState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$HomeStateCopyWith<HomeState> get copyWith => _$HomeStateCopyWithImpl<HomeState>(this as HomeState, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  properties
    ..add(DiagnosticsProperty('type', 'HomeState'))
    ..add(DiagnosticsProperty('isLoading', isLoading))..add(DiagnosticsProperty('isRefreshing', isRefreshing))..add(DiagnosticsProperty('errorMessage', errorMessage))..add(DiagnosticsProperty('programmes', programmes))..add(DiagnosticsProperty('pinnedProgrammeIds', pinnedProgrammeIds))..add(DiagnosticsProperty('spotlightEntries', spotlightEntries));
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is HomeState&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.isRefreshing, isRefreshing) || other.isRefreshing == isRefreshing)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&const DeepCollectionEquality().equals(other.programmes, programmes)&&const DeepCollectionEquality().equals(other.pinnedProgrammeIds, pinnedProgrammeIds)&&const DeepCollectionEquality().equals(other.spotlightEntries, spotlightEntries));
}


@override
int get hashCode => Object.hash(runtimeType,isLoading,isRefreshing,errorMessage,const DeepCollectionEquality().hash(programmes),const DeepCollectionEquality().hash(pinnedProgrammeIds),const DeepCollectionEquality().hash(spotlightEntries));

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  return 'HomeState(isLoading: $isLoading, isRefreshing: $isRefreshing, errorMessage: $errorMessage, programmes: $programmes, pinnedProgrammeIds: $pinnedProgrammeIds, spotlightEntries: $spotlightEntries)';
}


}

/// @nodoc
abstract mixin class $HomeStateCopyWith<$Res>  {
  factory $HomeStateCopyWith(HomeState value, $Res Function(HomeState) _then) = _$HomeStateCopyWithImpl;
@useResult
$Res call({
 bool isLoading, bool isRefreshing, String? errorMessage, List<Programme> programmes, List<String> pinnedProgrammeIds, List<SpotlightEntry> spotlightEntries
});




}
/// @nodoc
class _$HomeStateCopyWithImpl<$Res>
    implements $HomeStateCopyWith<$Res> {
  _$HomeStateCopyWithImpl(this._self, this._then);

  final HomeState _self;
  final $Res Function(HomeState) _then;

/// Create a copy of HomeState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? isLoading = null,Object? isRefreshing = null,Object? errorMessage = freezed,Object? programmes = null,Object? pinnedProgrammeIds = null,Object? spotlightEntries = null,}) {
  return _then(_self.copyWith(
isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,isRefreshing: null == isRefreshing ? _self.isRefreshing : isRefreshing // ignore: cast_nullable_to_non_nullable
as bool,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,programmes: null == programmes ? _self.programmes : programmes // ignore: cast_nullable_to_non_nullable
as List<Programme>,pinnedProgrammeIds: null == pinnedProgrammeIds ? _self.pinnedProgrammeIds : pinnedProgrammeIds // ignore: cast_nullable_to_non_nullable
as List<String>,spotlightEntries: null == spotlightEntries ? _self.spotlightEntries : spotlightEntries // ignore: cast_nullable_to_non_nullable
as List<SpotlightEntry>,
  ));
}

}


/// Adds pattern-matching-related methods to [HomeState].
extension HomeStatePatterns on HomeState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _HomeState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _HomeState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _HomeState value)  $default,){
final _that = this;
switch (_that) {
case _HomeState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _HomeState value)?  $default,){
final _that = this;
switch (_that) {
case _HomeState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool isLoading,  bool isRefreshing,  String? errorMessage,  List<Programme> programmes,  List<String> pinnedProgrammeIds,  List<SpotlightEntry> spotlightEntries)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _HomeState() when $default != null:
return $default(_that.isLoading,_that.isRefreshing,_that.errorMessage,_that.programmes,_that.pinnedProgrammeIds,_that.spotlightEntries);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool isLoading,  bool isRefreshing,  String? errorMessage,  List<Programme> programmes,  List<String> pinnedProgrammeIds,  List<SpotlightEntry> spotlightEntries)  $default,) {final _that = this;
switch (_that) {
case _HomeState():
return $default(_that.isLoading,_that.isRefreshing,_that.errorMessage,_that.programmes,_that.pinnedProgrammeIds,_that.spotlightEntries);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool isLoading,  bool isRefreshing,  String? errorMessage,  List<Programme> programmes,  List<String> pinnedProgrammeIds,  List<SpotlightEntry> spotlightEntries)?  $default,) {final _that = this;
switch (_that) {
case _HomeState() when $default != null:
return $default(_that.isLoading,_that.isRefreshing,_that.errorMessage,_that.programmes,_that.pinnedProgrammeIds,_that.spotlightEntries);case _:
  return null;

}
}

}

/// @nodoc


class _HomeState extends HomeState with DiagnosticableTreeMixin {
  const _HomeState({this.isLoading = true, this.isRefreshing = false, this.errorMessage, final  List<Programme> programmes = const <Programme>[], final  List<String> pinnedProgrammeIds = const <String>[], final  List<SpotlightEntry> spotlightEntries = const <SpotlightEntry>[]}): _programmes = programmes,_pinnedProgrammeIds = pinnedProgrammeIds,_spotlightEntries = spotlightEntries,super._();
  

/// True while the initial catalogue request has not yet completed.
@override@JsonKey() final  bool isLoading;
/// True while a pull-to-refresh or retry is executing over existing content.
@override@JsonKey() final  bool isRefreshing;
/// Localized failure message shown only when no cached programmes exist.
@override final  String? errorMessage;
/// Raw programme catalogue returned by upstream.
 final  List<Programme> _programmes;
/// Raw programme catalogue returned by upstream.
@override@JsonKey() List<Programme> get programmes {
  if (_programmes is EqualUnmodifiableListView) return _programmes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_programmes);
}

/// Ordered list of pinned programme identifiers from user preferences.
 final  List<String> _pinnedProgrammeIds;
/// Ordered list of pinned programme identifiers from user preferences.
@override@JsonKey() List<String> get pinnedProgrammeIds {
  if (_pinnedProgrammeIds is EqualUnmodifiableListView) return _pinnedProgrammeIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_pinnedProgrammeIds);
}

/// Spotlight entries ordered pinned-first and supplemented up to 5 items.
 final  List<SpotlightEntry> _spotlightEntries;
/// Spotlight entries ordered pinned-first and supplemented up to 5 items.
@override@JsonKey() List<SpotlightEntry> get spotlightEntries {
  if (_spotlightEntries is EqualUnmodifiableListView) return _spotlightEntries;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_spotlightEntries);
}


/// Create a copy of HomeState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$HomeStateCopyWith<_HomeState> get copyWith => __$HomeStateCopyWithImpl<_HomeState>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  properties
    ..add(DiagnosticsProperty('type', 'HomeState'))
    ..add(DiagnosticsProperty('isLoading', isLoading))..add(DiagnosticsProperty('isRefreshing', isRefreshing))..add(DiagnosticsProperty('errorMessage', errorMessage))..add(DiagnosticsProperty('programmes', programmes))..add(DiagnosticsProperty('pinnedProgrammeIds', pinnedProgrammeIds))..add(DiagnosticsProperty('spotlightEntries', spotlightEntries));
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _HomeState&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.isRefreshing, isRefreshing) || other.isRefreshing == isRefreshing)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&const DeepCollectionEquality().equals(other._programmes, _programmes)&&const DeepCollectionEquality().equals(other._pinnedProgrammeIds, _pinnedProgrammeIds)&&const DeepCollectionEquality().equals(other._spotlightEntries, _spotlightEntries));
}


@override
int get hashCode => Object.hash(runtimeType,isLoading,isRefreshing,errorMessage,const DeepCollectionEquality().hash(_programmes),const DeepCollectionEquality().hash(_pinnedProgrammeIds),const DeepCollectionEquality().hash(_spotlightEntries));

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  return 'HomeState(isLoading: $isLoading, isRefreshing: $isRefreshing, errorMessage: $errorMessage, programmes: $programmes, pinnedProgrammeIds: $pinnedProgrammeIds, spotlightEntries: $spotlightEntries)';
}


}

/// @nodoc
abstract mixin class _$HomeStateCopyWith<$Res> implements $HomeStateCopyWith<$Res> {
  factory _$HomeStateCopyWith(_HomeState value, $Res Function(_HomeState) _then) = __$HomeStateCopyWithImpl;
@override @useResult
$Res call({
 bool isLoading, bool isRefreshing, String? errorMessage, List<Programme> programmes, List<String> pinnedProgrammeIds, List<SpotlightEntry> spotlightEntries
});




}
/// @nodoc
class __$HomeStateCopyWithImpl<$Res>
    implements _$HomeStateCopyWith<$Res> {
  __$HomeStateCopyWithImpl(this._self, this._then);

  final _HomeState _self;
  final $Res Function(_HomeState) _then;

/// Create a copy of HomeState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? isLoading = null,Object? isRefreshing = null,Object? errorMessage = freezed,Object? programmes = null,Object? pinnedProgrammeIds = null,Object? spotlightEntries = null,}) {
  return _then(_HomeState(
isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,isRefreshing: null == isRefreshing ? _self.isRefreshing : isRefreshing // ignore: cast_nullable_to_non_nullable
as bool,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,programmes: null == programmes ? _self._programmes : programmes // ignore: cast_nullable_to_non_nullable
as List<Programme>,pinnedProgrammeIds: null == pinnedProgrammeIds ? _self._pinnedProgrammeIds : pinnedProgrammeIds // ignore: cast_nullable_to_non_nullable
as List<String>,spotlightEntries: null == spotlightEntries ? _self._spotlightEntries : spotlightEntries // ignore: cast_nullable_to_non_nullable
as List<SpotlightEntry>,
  ));
}


}

// dart format on
