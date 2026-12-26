// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'user_preferences.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$UserPreferences {

/// Selected light/dark/system theme preference.
 ThemePreference get themeMode;/// Whether Android 12+ dynamic wallpaper theming is enabled.
 bool get useDynamicColor;/// Ordered list of user-pinned programme identifiers shown first on Home and Search.
 List<String> get pinnedProgrammeIds;/// Default playback speed multiplier applied when launching the video player.
 double get defaultPlaybackSpeed;/// Whether opening or switching episodes starts playback automatically.
 bool get autoPlay;/// Whether completing an episode automatically advances to the next playable item.
 bool get autoPlayNext;/// Preferred MP4 quality tier when enqueueing offline downloads.
 DownloadQuality get defaultDownloadQuality;/// Whether background downloads should wait for an unmetered Wi-Fi connection.
 bool get wifiOnlyDownloads;
/// Create a copy of UserPreferences
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UserPreferencesCopyWith<UserPreferences> get copyWith => _$UserPreferencesCopyWithImpl<UserPreferences>(this as UserPreferences, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UserPreferences&&(identical(other.themeMode, themeMode) || other.themeMode == themeMode)&&(identical(other.useDynamicColor, useDynamicColor) || other.useDynamicColor == useDynamicColor)&&const DeepCollectionEquality().equals(other.pinnedProgrammeIds, pinnedProgrammeIds)&&(identical(other.defaultPlaybackSpeed, defaultPlaybackSpeed) || other.defaultPlaybackSpeed == defaultPlaybackSpeed)&&(identical(other.autoPlay, autoPlay) || other.autoPlay == autoPlay)&&(identical(other.autoPlayNext, autoPlayNext) || other.autoPlayNext == autoPlayNext)&&(identical(other.defaultDownloadQuality, defaultDownloadQuality) || other.defaultDownloadQuality == defaultDownloadQuality)&&(identical(other.wifiOnlyDownloads, wifiOnlyDownloads) || other.wifiOnlyDownloads == wifiOnlyDownloads));
}


@override
int get hashCode => Object.hash(runtimeType,themeMode,useDynamicColor,const DeepCollectionEquality().hash(pinnedProgrammeIds),defaultPlaybackSpeed,autoPlay,autoPlayNext,defaultDownloadQuality,wifiOnlyDownloads);

@override
String toString() {
  return 'UserPreferences(themeMode: $themeMode, useDynamicColor: $useDynamicColor, pinnedProgrammeIds: $pinnedProgrammeIds, defaultPlaybackSpeed: $defaultPlaybackSpeed, autoPlay: $autoPlay, autoPlayNext: $autoPlayNext, defaultDownloadQuality: $defaultDownloadQuality, wifiOnlyDownloads: $wifiOnlyDownloads)';
}


}

/// @nodoc
abstract mixin class $UserPreferencesCopyWith<$Res>  {
  factory $UserPreferencesCopyWith(UserPreferences value, $Res Function(UserPreferences) _then) = _$UserPreferencesCopyWithImpl;
@useResult
$Res call({
 ThemePreference themeMode, bool useDynamicColor, List<String> pinnedProgrammeIds, double defaultPlaybackSpeed, bool autoPlay, bool autoPlayNext, DownloadQuality defaultDownloadQuality, bool wifiOnlyDownloads
});




}
/// @nodoc
class _$UserPreferencesCopyWithImpl<$Res>
    implements $UserPreferencesCopyWith<$Res> {
  _$UserPreferencesCopyWithImpl(this._self, this._then);

  final UserPreferences _self;
  final $Res Function(UserPreferences) _then;

/// Create a copy of UserPreferences
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? themeMode = null,Object? useDynamicColor = null,Object? pinnedProgrammeIds = null,Object? defaultPlaybackSpeed = null,Object? autoPlay = null,Object? autoPlayNext = null,Object? defaultDownloadQuality = null,Object? wifiOnlyDownloads = null,}) {
  return _then(_self.copyWith(
themeMode: null == themeMode ? _self.themeMode : themeMode // ignore: cast_nullable_to_non_nullable
as ThemePreference,useDynamicColor: null == useDynamicColor ? _self.useDynamicColor : useDynamicColor // ignore: cast_nullable_to_non_nullable
as bool,pinnedProgrammeIds: null == pinnedProgrammeIds ? _self.pinnedProgrammeIds : pinnedProgrammeIds // ignore: cast_nullable_to_non_nullable
as List<String>,defaultPlaybackSpeed: null == defaultPlaybackSpeed ? _self.defaultPlaybackSpeed : defaultPlaybackSpeed // ignore: cast_nullable_to_non_nullable
as double,autoPlay: null == autoPlay ? _self.autoPlay : autoPlay // ignore: cast_nullable_to_non_nullable
as bool,autoPlayNext: null == autoPlayNext ? _self.autoPlayNext : autoPlayNext // ignore: cast_nullable_to_non_nullable
as bool,defaultDownloadQuality: null == defaultDownloadQuality ? _self.defaultDownloadQuality : defaultDownloadQuality // ignore: cast_nullable_to_non_nullable
as DownloadQuality,wifiOnlyDownloads: null == wifiOnlyDownloads ? _self.wifiOnlyDownloads : wifiOnlyDownloads // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [UserPreferences].
extension UserPreferencesPatterns on UserPreferences {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UserPreferences value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UserPreferences() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UserPreferences value)  $default,){
final _that = this;
switch (_that) {
case _UserPreferences():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UserPreferences value)?  $default,){
final _that = this;
switch (_that) {
case _UserPreferences() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ThemePreference themeMode,  bool useDynamicColor,  List<String> pinnedProgrammeIds,  double defaultPlaybackSpeed,  bool autoPlay,  bool autoPlayNext,  DownloadQuality defaultDownloadQuality,  bool wifiOnlyDownloads)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UserPreferences() when $default != null:
return $default(_that.themeMode,_that.useDynamicColor,_that.pinnedProgrammeIds,_that.defaultPlaybackSpeed,_that.autoPlay,_that.autoPlayNext,_that.defaultDownloadQuality,_that.wifiOnlyDownloads);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ThemePreference themeMode,  bool useDynamicColor,  List<String> pinnedProgrammeIds,  double defaultPlaybackSpeed,  bool autoPlay,  bool autoPlayNext,  DownloadQuality defaultDownloadQuality,  bool wifiOnlyDownloads)  $default,) {final _that = this;
switch (_that) {
case _UserPreferences():
return $default(_that.themeMode,_that.useDynamicColor,_that.pinnedProgrammeIds,_that.defaultPlaybackSpeed,_that.autoPlay,_that.autoPlayNext,_that.defaultDownloadQuality,_that.wifiOnlyDownloads);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ThemePreference themeMode,  bool useDynamicColor,  List<String> pinnedProgrammeIds,  double defaultPlaybackSpeed,  bool autoPlay,  bool autoPlayNext,  DownloadQuality defaultDownloadQuality,  bool wifiOnlyDownloads)?  $default,) {final _that = this;
switch (_that) {
case _UserPreferences() when $default != null:
return $default(_that.themeMode,_that.useDynamicColor,_that.pinnedProgrammeIds,_that.defaultPlaybackSpeed,_that.autoPlay,_that.autoPlayNext,_that.defaultDownloadQuality,_that.wifiOnlyDownloads);case _:
  return null;

}
}

}

/// @nodoc


class _UserPreferences implements UserPreferences {
  const _UserPreferences({this.themeMode = ThemePreference.system, this.useDynamicColor = false, final  List<String> pinnedProgrammeIds = const <String>[], this.defaultPlaybackSpeed = 1.0, this.autoPlay = true, this.autoPlayNext = true, this.defaultDownloadQuality = DownloadQuality.original, this.wifiOnlyDownloads = false}): _pinnedProgrammeIds = pinnedProgrammeIds;
  

/// Selected light/dark/system theme preference.
@override@JsonKey() final  ThemePreference themeMode;
/// Whether Android 12+ dynamic wallpaper theming is enabled.
@override@JsonKey() final  bool useDynamicColor;
/// Ordered list of user-pinned programme identifiers shown first on Home and Search.
 final  List<String> _pinnedProgrammeIds;
/// Ordered list of user-pinned programme identifiers shown first on Home and Search.
@override@JsonKey() List<String> get pinnedProgrammeIds {
  if (_pinnedProgrammeIds is EqualUnmodifiableListView) return _pinnedProgrammeIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_pinnedProgrammeIds);
}

/// Default playback speed multiplier applied when launching the video player.
@override@JsonKey() final  double defaultPlaybackSpeed;
/// Whether opening or switching episodes starts playback automatically.
@override@JsonKey() final  bool autoPlay;
/// Whether completing an episode automatically advances to the next playable item.
@override@JsonKey() final  bool autoPlayNext;
/// Preferred MP4 quality tier when enqueueing offline downloads.
@override@JsonKey() final  DownloadQuality defaultDownloadQuality;
/// Whether background downloads should wait for an unmetered Wi-Fi connection.
@override@JsonKey() final  bool wifiOnlyDownloads;

/// Create a copy of UserPreferences
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UserPreferencesCopyWith<_UserPreferences> get copyWith => __$UserPreferencesCopyWithImpl<_UserPreferences>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _UserPreferences&&(identical(other.themeMode, themeMode) || other.themeMode == themeMode)&&(identical(other.useDynamicColor, useDynamicColor) || other.useDynamicColor == useDynamicColor)&&const DeepCollectionEquality().equals(other._pinnedProgrammeIds, _pinnedProgrammeIds)&&(identical(other.defaultPlaybackSpeed, defaultPlaybackSpeed) || other.defaultPlaybackSpeed == defaultPlaybackSpeed)&&(identical(other.autoPlay, autoPlay) || other.autoPlay == autoPlay)&&(identical(other.autoPlayNext, autoPlayNext) || other.autoPlayNext == autoPlayNext)&&(identical(other.defaultDownloadQuality, defaultDownloadQuality) || other.defaultDownloadQuality == defaultDownloadQuality)&&(identical(other.wifiOnlyDownloads, wifiOnlyDownloads) || other.wifiOnlyDownloads == wifiOnlyDownloads));
}


@override
int get hashCode => Object.hash(runtimeType,themeMode,useDynamicColor,const DeepCollectionEquality().hash(_pinnedProgrammeIds),defaultPlaybackSpeed,autoPlay,autoPlayNext,defaultDownloadQuality,wifiOnlyDownloads);

@override
String toString() {
  return 'UserPreferences(themeMode: $themeMode, useDynamicColor: $useDynamicColor, pinnedProgrammeIds: $pinnedProgrammeIds, defaultPlaybackSpeed: $defaultPlaybackSpeed, autoPlay: $autoPlay, autoPlayNext: $autoPlayNext, defaultDownloadQuality: $defaultDownloadQuality, wifiOnlyDownloads: $wifiOnlyDownloads)';
}


}

/// @nodoc
abstract mixin class _$UserPreferencesCopyWith<$Res> implements $UserPreferencesCopyWith<$Res> {
  factory _$UserPreferencesCopyWith(_UserPreferences value, $Res Function(_UserPreferences) _then) = __$UserPreferencesCopyWithImpl;
@override @useResult
$Res call({
 ThemePreference themeMode, bool useDynamicColor, List<String> pinnedProgrammeIds, double defaultPlaybackSpeed, bool autoPlay, bool autoPlayNext, DownloadQuality defaultDownloadQuality, bool wifiOnlyDownloads
});




}
/// @nodoc
class __$UserPreferencesCopyWithImpl<$Res>
    implements _$UserPreferencesCopyWith<$Res> {
  __$UserPreferencesCopyWithImpl(this._self, this._then);

  final _UserPreferences _self;
  final $Res Function(_UserPreferences) _then;

/// Create a copy of UserPreferences
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? themeMode = null,Object? useDynamicColor = null,Object? pinnedProgrammeIds = null,Object? defaultPlaybackSpeed = null,Object? autoPlay = null,Object? autoPlayNext = null,Object? defaultDownloadQuality = null,Object? wifiOnlyDownloads = null,}) {
  return _then(_UserPreferences(
themeMode: null == themeMode ? _self.themeMode : themeMode // ignore: cast_nullable_to_non_nullable
as ThemePreference,useDynamicColor: null == useDynamicColor ? _self.useDynamicColor : useDynamicColor // ignore: cast_nullable_to_non_nullable
as bool,pinnedProgrammeIds: null == pinnedProgrammeIds ? _self._pinnedProgrammeIds : pinnedProgrammeIds // ignore: cast_nullable_to_non_nullable
as List<String>,defaultPlaybackSpeed: null == defaultPlaybackSpeed ? _self.defaultPlaybackSpeed : defaultPlaybackSpeed // ignore: cast_nullable_to_non_nullable
as double,autoPlay: null == autoPlay ? _self.autoPlay : autoPlay // ignore: cast_nullable_to_non_nullable
as bool,autoPlayNext: null == autoPlayNext ? _self.autoPlayNext : autoPlayNext // ignore: cast_nullable_to_non_nullable
as bool,defaultDownloadQuality: null == defaultDownloadQuality ? _self.defaultDownloadQuality : defaultDownloadQuality // ignore: cast_nullable_to_non_nullable
as DownloadQuality,wifiOnlyDownloads: null == wifiOnlyDownloads ? _self.wifiOnlyDownloads : wifiOnlyDownloads // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
