// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'sctv_playback_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$SctvPlaybackItem {

/// Parent programme identifier (preserved as String for Snowflake IDs).
 String get programmeId;/// Display name of the parent programme.
 String get programmeName;/// Broadcast edition identifier.
 String get dateId;/// Calendar broadcast date (`YYYY-MM-DD`), or `null` when unavailable.
 String? get broadcastDate;/// Clip or episode identifier.
 String get contentId;/// Display title of the clip or episode.
 String get title;/// Validated cover image URL, or `null` when unavailable.
 String? get coverUrl;/// Primary (original-quality) online MP4 stream URL, if available.
 String? get videoUrl;/// Secondary (standard-definition) online MP4 stream URL, if available.
 String? get standardVideoUrl;/// Upstream publication timestamp (`YYYY-MM-DD HH:mm:ss`), if available.
 String? get pubTime;/// Whether this item has a playable online or local source.
 bool get playable;/// Known local file path or URI when launched from an offline download queue.
 String? get offlineLocalPath;/// Quality label recorded for the offline file (`原画` or `标清`).
 String? get offlineQualityLabel;/// Whether this item belongs to a zero-network offline playback queue.
 bool get isOfflineMode;
/// Create a copy of SctvPlaybackItem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SctvPlaybackItemCopyWith<SctvPlaybackItem> get copyWith => _$SctvPlaybackItemCopyWithImpl<SctvPlaybackItem>(this as SctvPlaybackItem, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SctvPlaybackItem&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.contentId, contentId) || other.contentId == contentId)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.videoUrl, videoUrl) || other.videoUrl == videoUrl)&&(identical(other.standardVideoUrl, standardVideoUrl) || other.standardVideoUrl == standardVideoUrl)&&(identical(other.pubTime, pubTime) || other.pubTime == pubTime)&&(identical(other.playable, playable) || other.playable == playable)&&(identical(other.offlineLocalPath, offlineLocalPath) || other.offlineLocalPath == offlineLocalPath)&&(identical(other.offlineQualityLabel, offlineQualityLabel) || other.offlineQualityLabel == offlineQualityLabel)&&(identical(other.isOfflineMode, isOfflineMode) || other.isOfflineMode == isOfflineMode));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,dateId,broadcastDate,contentId,title,coverUrl,videoUrl,standardVideoUrl,pubTime,playable,offlineLocalPath,offlineQualityLabel,isOfflineMode);

@override
String toString() {
  return 'SctvPlaybackItem(programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, contentId: $contentId, title: $title, coverUrl: $coverUrl, videoUrl: $videoUrl, standardVideoUrl: $standardVideoUrl, pubTime: $pubTime, playable: $playable, offlineLocalPath: $offlineLocalPath, offlineQualityLabel: $offlineQualityLabel, isOfflineMode: $isOfflineMode)';
}


}

/// @nodoc
abstract mixin class $SctvPlaybackItemCopyWith<$Res>  {
  factory $SctvPlaybackItemCopyWith(SctvPlaybackItem value, $Res Function(SctvPlaybackItem) _then) = _$SctvPlaybackItemCopyWithImpl;
@useResult
$Res call({
 String programmeId, String programmeName, String dateId, String? broadcastDate, String contentId, String title, String? coverUrl, String? videoUrl, String? standardVideoUrl, String? pubTime, bool playable, String? offlineLocalPath, String? offlineQualityLabel, bool isOfflineMode
});




}
/// @nodoc
class _$SctvPlaybackItemCopyWithImpl<$Res>
    implements $SctvPlaybackItemCopyWith<$Res> {
  _$SctvPlaybackItemCopyWithImpl(this._self, this._then);

  final SctvPlaybackItem _self;
  final $Res Function(SctvPlaybackItem) _then;

/// Create a copy of SctvPlaybackItem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? contentId = null,Object? title = null,Object? coverUrl = freezed,Object? videoUrl = freezed,Object? standardVideoUrl = freezed,Object? pubTime = freezed,Object? playable = null,Object? offlineLocalPath = freezed,Object? offlineQualityLabel = freezed,Object? isOfflineMode = null,}) {
  return _then(_self.copyWith(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,contentId: null == contentId ? _self.contentId : contentId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,videoUrl: freezed == videoUrl ? _self.videoUrl : videoUrl // ignore: cast_nullable_to_non_nullable
as String?,standardVideoUrl: freezed == standardVideoUrl ? _self.standardVideoUrl : standardVideoUrl // ignore: cast_nullable_to_non_nullable
as String?,pubTime: freezed == pubTime ? _self.pubTime : pubTime // ignore: cast_nullable_to_non_nullable
as String?,playable: null == playable ? _self.playable : playable // ignore: cast_nullable_to_non_nullable
as bool,offlineLocalPath: freezed == offlineLocalPath ? _self.offlineLocalPath : offlineLocalPath // ignore: cast_nullable_to_non_nullable
as String?,offlineQualityLabel: freezed == offlineQualityLabel ? _self.offlineQualityLabel : offlineQualityLabel // ignore: cast_nullable_to_non_nullable
as String?,isOfflineMode: null == isOfflineMode ? _self.isOfflineMode : isOfflineMode // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [SctvPlaybackItem].
extension SctvPlaybackItemPatterns on SctvPlaybackItem {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SctvPlaybackItem value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SctvPlaybackItem() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SctvPlaybackItem value)  $default,){
final _that = this;
switch (_that) {
case _SctvPlaybackItem():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SctvPlaybackItem value)?  $default,){
final _that = this;
switch (_that) {
case _SctvPlaybackItem() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  String? videoUrl,  String? standardVideoUrl,  String? pubTime,  bool playable,  String? offlineLocalPath,  String? offlineQualityLabel,  bool isOfflineMode)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SctvPlaybackItem() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.videoUrl,_that.standardVideoUrl,_that.pubTime,_that.playable,_that.offlineLocalPath,_that.offlineQualityLabel,_that.isOfflineMode);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  String? videoUrl,  String? standardVideoUrl,  String? pubTime,  bool playable,  String? offlineLocalPath,  String? offlineQualityLabel,  bool isOfflineMode)  $default,) {final _that = this;
switch (_that) {
case _SctvPlaybackItem():
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.videoUrl,_that.standardVideoUrl,_that.pubTime,_that.playable,_that.offlineLocalPath,_that.offlineQualityLabel,_that.isOfflineMode);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String programmeId,  String programmeName,  String dateId,  String? broadcastDate,  String contentId,  String title,  String? coverUrl,  String? videoUrl,  String? standardVideoUrl,  String? pubTime,  bool playable,  String? offlineLocalPath,  String? offlineQualityLabel,  bool isOfflineMode)?  $default,) {final _that = this;
switch (_that) {
case _SctvPlaybackItem() when $default != null:
return $default(_that.programmeId,_that.programmeName,_that.dateId,_that.broadcastDate,_that.contentId,_that.title,_that.coverUrl,_that.videoUrl,_that.standardVideoUrl,_that.pubTime,_that.playable,_that.offlineLocalPath,_that.offlineQualityLabel,_that.isOfflineMode);case _:
  return null;

}
}

}

/// @nodoc


class _SctvPlaybackItem implements SctvPlaybackItem {
  const _SctvPlaybackItem({required this.programmeId, required this.programmeName, required this.dateId, required this.broadcastDate, required this.contentId, required this.title, required this.coverUrl, required this.videoUrl, this.standardVideoUrl, this.pubTime, required this.playable, this.offlineLocalPath, this.offlineQualityLabel, this.isOfflineMode = false});
  

/// Parent programme identifier (preserved as String for Snowflake IDs).
@override final  String programmeId;
/// Display name of the parent programme.
@override final  String programmeName;
/// Broadcast edition identifier.
@override final  String dateId;
/// Calendar broadcast date (`YYYY-MM-DD`), or `null` when unavailable.
@override final  String? broadcastDate;
/// Clip or episode identifier.
@override final  String contentId;
/// Display title of the clip or episode.
@override final  String title;
/// Validated cover image URL, or `null` when unavailable.
@override final  String? coverUrl;
/// Primary (original-quality) online MP4 stream URL, if available.
@override final  String? videoUrl;
/// Secondary (standard-definition) online MP4 stream URL, if available.
@override final  String? standardVideoUrl;
/// Upstream publication timestamp (`YYYY-MM-DD HH:mm:ss`), if available.
@override final  String? pubTime;
/// Whether this item has a playable online or local source.
@override final  bool playable;
/// Known local file path or URI when launched from an offline download queue.
@override final  String? offlineLocalPath;
/// Quality label recorded for the offline file (`原画` or `标清`).
@override final  String? offlineQualityLabel;
/// Whether this item belongs to a zero-network offline playback queue.
@override@JsonKey() final  bool isOfflineMode;

/// Create a copy of SctvPlaybackItem
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SctvPlaybackItemCopyWith<_SctvPlaybackItem> get copyWith => __$SctvPlaybackItemCopyWithImpl<_SctvPlaybackItem>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _SctvPlaybackItem&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateId, dateId) || other.dateId == dateId)&&(identical(other.broadcastDate, broadcastDate) || other.broadcastDate == broadcastDate)&&(identical(other.contentId, contentId) || other.contentId == contentId)&&(identical(other.title, title) || other.title == title)&&(identical(other.coverUrl, coverUrl) || other.coverUrl == coverUrl)&&(identical(other.videoUrl, videoUrl) || other.videoUrl == videoUrl)&&(identical(other.standardVideoUrl, standardVideoUrl) || other.standardVideoUrl == standardVideoUrl)&&(identical(other.pubTime, pubTime) || other.pubTime == pubTime)&&(identical(other.playable, playable) || other.playable == playable)&&(identical(other.offlineLocalPath, offlineLocalPath) || other.offlineLocalPath == offlineLocalPath)&&(identical(other.offlineQualityLabel, offlineQualityLabel) || other.offlineQualityLabel == offlineQualityLabel)&&(identical(other.isOfflineMode, isOfflineMode) || other.isOfflineMode == isOfflineMode));
}


@override
int get hashCode => Object.hash(runtimeType,programmeId,programmeName,dateId,broadcastDate,contentId,title,coverUrl,videoUrl,standardVideoUrl,pubTime,playable,offlineLocalPath,offlineQualityLabel,isOfflineMode);

@override
String toString() {
  return 'SctvPlaybackItem(programmeId: $programmeId, programmeName: $programmeName, dateId: $dateId, broadcastDate: $broadcastDate, contentId: $contentId, title: $title, coverUrl: $coverUrl, videoUrl: $videoUrl, standardVideoUrl: $standardVideoUrl, pubTime: $pubTime, playable: $playable, offlineLocalPath: $offlineLocalPath, offlineQualityLabel: $offlineQualityLabel, isOfflineMode: $isOfflineMode)';
}


}

/// @nodoc
abstract mixin class _$SctvPlaybackItemCopyWith<$Res> implements $SctvPlaybackItemCopyWith<$Res> {
  factory _$SctvPlaybackItemCopyWith(_SctvPlaybackItem value, $Res Function(_SctvPlaybackItem) _then) = __$SctvPlaybackItemCopyWithImpl;
@override @useResult
$Res call({
 String programmeId, String programmeName, String dateId, String? broadcastDate, String contentId, String title, String? coverUrl, String? videoUrl, String? standardVideoUrl, String? pubTime, bool playable, String? offlineLocalPath, String? offlineQualityLabel, bool isOfflineMode
});




}
/// @nodoc
class __$SctvPlaybackItemCopyWithImpl<$Res>
    implements _$SctvPlaybackItemCopyWith<$Res> {
  __$SctvPlaybackItemCopyWithImpl(this._self, this._then);

  final _SctvPlaybackItem _self;
  final $Res Function(_SctvPlaybackItem) _then;

/// Create a copy of SctvPlaybackItem
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? programmeId = null,Object? programmeName = null,Object? dateId = null,Object? broadcastDate = freezed,Object? contentId = null,Object? title = null,Object? coverUrl = freezed,Object? videoUrl = freezed,Object? standardVideoUrl = freezed,Object? pubTime = freezed,Object? playable = null,Object? offlineLocalPath = freezed,Object? offlineQualityLabel = freezed,Object? isOfflineMode = null,}) {
  return _then(_SctvPlaybackItem(
programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateId: null == dateId ? _self.dateId : dateId // ignore: cast_nullable_to_non_nullable
as String,broadcastDate: freezed == broadcastDate ? _self.broadcastDate : broadcastDate // ignore: cast_nullable_to_non_nullable
as String?,contentId: null == contentId ? _self.contentId : contentId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,coverUrl: freezed == coverUrl ? _self.coverUrl : coverUrl // ignore: cast_nullable_to_non_nullable
as String?,videoUrl: freezed == videoUrl ? _self.videoUrl : videoUrl // ignore: cast_nullable_to_non_nullable
as String?,standardVideoUrl: freezed == standardVideoUrl ? _self.standardVideoUrl : standardVideoUrl // ignore: cast_nullable_to_non_nullable
as String?,pubTime: freezed == pubTime ? _self.pubTime : pubTime // ignore: cast_nullable_to_non_nullable
as String?,playable: null == playable ? _self.playable : playable // ignore: cast_nullable_to_non_nullable
as bool,offlineLocalPath: freezed == offlineLocalPath ? _self.offlineLocalPath : offlineLocalPath // ignore: cast_nullable_to_non_nullable
as String?,offlineQualityLabel: freezed == offlineQualityLabel ? _self.offlineQualityLabel : offlineQualityLabel // ignore: cast_nullable_to_non_nullable
as String?,isOfflineMode: null == isOfflineMode ? _self.isOfflineMode : isOfflineMode // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$SctvPlaybackState {

/// Ordered playback queue currently loaded in the player.
 List<SctvPlaybackItem> get queue;/// Index of the active item in [queue], or `-1` when empty.
 int get currentIndex;/// High-level playback lifecycle status.
 SctvPlaybackStatus get status;/// Active playback position.
 Duration get position;/// Total duration of the active clip.
 Duration get duration;/// Furthest buffered position of the active clip.
 Duration get bufferedPosition;/// Quality tier currently loaded or requested.
 DownloadQuality get activeQuality;/// User-facing badge label (for example, `原画`, `标清 · 已离线`).
 String get qualityBadgeLabel;/// Whether the active stream is currently reading from a verified local file.
 bool get isPlayingOfflineFile;/// Active playback speed multiplier (may reflect temporary 2.0x long-press).
 double get speed;/// Independent preference controlling whether opening/switching clips plays automatically.
 bool get autoPlay;/// Independent preference controlling whether natural completion advances and plays.
 bool get autoPlayNext;/// Whether native Picture-in-Picture is supported in the current view/state.
 bool get isPipSupported;/// Whether Picture-in-Picture is currently active.
 bool get isPipActive;/// Optional dismissible resume hint (`已从 MM:SS 继续播放`).
 String? get resumeHint;/// Seek position associated with [resumeHint].
 Duration? get resumeHintPosition;/// Localized error message when [status] is [SctvPlaybackStatus.error].
 String? get errorMessage;
/// Create a copy of SctvPlaybackState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SctvPlaybackStateCopyWith<SctvPlaybackState> get copyWith => _$SctvPlaybackStateCopyWithImpl<SctvPlaybackState>(this as SctvPlaybackState, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SctvPlaybackState&&const DeepCollectionEquality().equals(other.queue, queue)&&(identical(other.currentIndex, currentIndex) || other.currentIndex == currentIndex)&&(identical(other.status, status) || other.status == status)&&(identical(other.position, position) || other.position == position)&&(identical(other.duration, duration) || other.duration == duration)&&(identical(other.bufferedPosition, bufferedPosition) || other.bufferedPosition == bufferedPosition)&&(identical(other.activeQuality, activeQuality) || other.activeQuality == activeQuality)&&(identical(other.qualityBadgeLabel, qualityBadgeLabel) || other.qualityBadgeLabel == qualityBadgeLabel)&&(identical(other.isPlayingOfflineFile, isPlayingOfflineFile) || other.isPlayingOfflineFile == isPlayingOfflineFile)&&(identical(other.speed, speed) || other.speed == speed)&&(identical(other.autoPlay, autoPlay) || other.autoPlay == autoPlay)&&(identical(other.autoPlayNext, autoPlayNext) || other.autoPlayNext == autoPlayNext)&&(identical(other.isPipSupported, isPipSupported) || other.isPipSupported == isPipSupported)&&(identical(other.isPipActive, isPipActive) || other.isPipActive == isPipActive)&&(identical(other.resumeHint, resumeHint) || other.resumeHint == resumeHint)&&(identical(other.resumeHintPosition, resumeHintPosition) || other.resumeHintPosition == resumeHintPosition)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage));
}


@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(queue),currentIndex,status,position,duration,bufferedPosition,activeQuality,qualityBadgeLabel,isPlayingOfflineFile,speed,autoPlay,autoPlayNext,isPipSupported,isPipActive,resumeHint,resumeHintPosition,errorMessage);

@override
String toString() {
  return 'SctvPlaybackState(queue: $queue, currentIndex: $currentIndex, status: $status, position: $position, duration: $duration, bufferedPosition: $bufferedPosition, activeQuality: $activeQuality, qualityBadgeLabel: $qualityBadgeLabel, isPlayingOfflineFile: $isPlayingOfflineFile, speed: $speed, autoPlay: $autoPlay, autoPlayNext: $autoPlayNext, isPipSupported: $isPipSupported, isPipActive: $isPipActive, resumeHint: $resumeHint, resumeHintPosition: $resumeHintPosition, errorMessage: $errorMessage)';
}


}

/// @nodoc
abstract mixin class $SctvPlaybackStateCopyWith<$Res>  {
  factory $SctvPlaybackStateCopyWith(SctvPlaybackState value, $Res Function(SctvPlaybackState) _then) = _$SctvPlaybackStateCopyWithImpl;
@useResult
$Res call({
 List<SctvPlaybackItem> queue, int currentIndex, SctvPlaybackStatus status, Duration position, Duration duration, Duration bufferedPosition, DownloadQuality activeQuality, String qualityBadgeLabel, bool isPlayingOfflineFile, double speed, bool autoPlay, bool autoPlayNext, bool isPipSupported, bool isPipActive, String? resumeHint, Duration? resumeHintPosition, String? errorMessage
});




}
/// @nodoc
class _$SctvPlaybackStateCopyWithImpl<$Res>
    implements $SctvPlaybackStateCopyWith<$Res> {
  _$SctvPlaybackStateCopyWithImpl(this._self, this._then);

  final SctvPlaybackState _self;
  final $Res Function(SctvPlaybackState) _then;

/// Create a copy of SctvPlaybackState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? queue = null,Object? currentIndex = null,Object? status = null,Object? position = null,Object? duration = null,Object? bufferedPosition = null,Object? activeQuality = null,Object? qualityBadgeLabel = null,Object? isPlayingOfflineFile = null,Object? speed = null,Object? autoPlay = null,Object? autoPlayNext = null,Object? isPipSupported = null,Object? isPipActive = null,Object? resumeHint = freezed,Object? resumeHintPosition = freezed,Object? errorMessage = freezed,}) {
  return _then(_self.copyWith(
queue: null == queue ? _self.queue : queue // ignore: cast_nullable_to_non_nullable
as List<SctvPlaybackItem>,currentIndex: null == currentIndex ? _self.currentIndex : currentIndex // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as SctvPlaybackStatus,position: null == position ? _self.position : position // ignore: cast_nullable_to_non_nullable
as Duration,duration: null == duration ? _self.duration : duration // ignore: cast_nullable_to_non_nullable
as Duration,bufferedPosition: null == bufferedPosition ? _self.bufferedPosition : bufferedPosition // ignore: cast_nullable_to_non_nullable
as Duration,activeQuality: null == activeQuality ? _self.activeQuality : activeQuality // ignore: cast_nullable_to_non_nullable
as DownloadQuality,qualityBadgeLabel: null == qualityBadgeLabel ? _self.qualityBadgeLabel : qualityBadgeLabel // ignore: cast_nullable_to_non_nullable
as String,isPlayingOfflineFile: null == isPlayingOfflineFile ? _self.isPlayingOfflineFile : isPlayingOfflineFile // ignore: cast_nullable_to_non_nullable
as bool,speed: null == speed ? _self.speed : speed // ignore: cast_nullable_to_non_nullable
as double,autoPlay: null == autoPlay ? _self.autoPlay : autoPlay // ignore: cast_nullable_to_non_nullable
as bool,autoPlayNext: null == autoPlayNext ? _self.autoPlayNext : autoPlayNext // ignore: cast_nullable_to_non_nullable
as bool,isPipSupported: null == isPipSupported ? _self.isPipSupported : isPipSupported // ignore: cast_nullable_to_non_nullable
as bool,isPipActive: null == isPipActive ? _self.isPipActive : isPipActive // ignore: cast_nullable_to_non_nullable
as bool,resumeHint: freezed == resumeHint ? _self.resumeHint : resumeHint // ignore: cast_nullable_to_non_nullable
as String?,resumeHintPosition: freezed == resumeHintPosition ? _self.resumeHintPosition : resumeHintPosition // ignore: cast_nullable_to_non_nullable
as Duration?,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [SctvPlaybackState].
extension SctvPlaybackStatePatterns on SctvPlaybackState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SctvPlaybackState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SctvPlaybackState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SctvPlaybackState value)  $default,){
final _that = this;
switch (_that) {
case _SctvPlaybackState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SctvPlaybackState value)?  $default,){
final _that = this;
switch (_that) {
case _SctvPlaybackState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<SctvPlaybackItem> queue,  int currentIndex,  SctvPlaybackStatus status,  Duration position,  Duration duration,  Duration bufferedPosition,  DownloadQuality activeQuality,  String qualityBadgeLabel,  bool isPlayingOfflineFile,  double speed,  bool autoPlay,  bool autoPlayNext,  bool isPipSupported,  bool isPipActive,  String? resumeHint,  Duration? resumeHintPosition,  String? errorMessage)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SctvPlaybackState() when $default != null:
return $default(_that.queue,_that.currentIndex,_that.status,_that.position,_that.duration,_that.bufferedPosition,_that.activeQuality,_that.qualityBadgeLabel,_that.isPlayingOfflineFile,_that.speed,_that.autoPlay,_that.autoPlayNext,_that.isPipSupported,_that.isPipActive,_that.resumeHint,_that.resumeHintPosition,_that.errorMessage);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<SctvPlaybackItem> queue,  int currentIndex,  SctvPlaybackStatus status,  Duration position,  Duration duration,  Duration bufferedPosition,  DownloadQuality activeQuality,  String qualityBadgeLabel,  bool isPlayingOfflineFile,  double speed,  bool autoPlay,  bool autoPlayNext,  bool isPipSupported,  bool isPipActive,  String? resumeHint,  Duration? resumeHintPosition,  String? errorMessage)  $default,) {final _that = this;
switch (_that) {
case _SctvPlaybackState():
return $default(_that.queue,_that.currentIndex,_that.status,_that.position,_that.duration,_that.bufferedPosition,_that.activeQuality,_that.qualityBadgeLabel,_that.isPlayingOfflineFile,_that.speed,_that.autoPlay,_that.autoPlayNext,_that.isPipSupported,_that.isPipActive,_that.resumeHint,_that.resumeHintPosition,_that.errorMessage);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<SctvPlaybackItem> queue,  int currentIndex,  SctvPlaybackStatus status,  Duration position,  Duration duration,  Duration bufferedPosition,  DownloadQuality activeQuality,  String qualityBadgeLabel,  bool isPlayingOfflineFile,  double speed,  bool autoPlay,  bool autoPlayNext,  bool isPipSupported,  bool isPipActive,  String? resumeHint,  Duration? resumeHintPosition,  String? errorMessage)?  $default,) {final _that = this;
switch (_that) {
case _SctvPlaybackState() when $default != null:
return $default(_that.queue,_that.currentIndex,_that.status,_that.position,_that.duration,_that.bufferedPosition,_that.activeQuality,_that.qualityBadgeLabel,_that.isPlayingOfflineFile,_that.speed,_that.autoPlay,_that.autoPlayNext,_that.isPipSupported,_that.isPipActive,_that.resumeHint,_that.resumeHintPosition,_that.errorMessage);case _:
  return null;

}
}

}

/// @nodoc


class _SctvPlaybackState extends SctvPlaybackState {
  const _SctvPlaybackState({final  List<SctvPlaybackItem> queue = const <SctvPlaybackItem>[], this.currentIndex = -1, this.status = SctvPlaybackStatus.idle, this.position = Duration.zero, this.duration = Duration.zero, this.bufferedPosition = Duration.zero, this.activeQuality = DownloadQuality.original, this.qualityBadgeLabel = '原画', this.isPlayingOfflineFile = false, this.speed = 1.0, this.autoPlay = true, this.autoPlayNext = true, this.isPipSupported = false, this.isPipActive = false, this.resumeHint, this.resumeHintPosition, this.errorMessage}): _queue = queue,super._();
  

/// Ordered playback queue currently loaded in the player.
 final  List<SctvPlaybackItem> _queue;
/// Ordered playback queue currently loaded in the player.
@override@JsonKey() List<SctvPlaybackItem> get queue {
  if (_queue is EqualUnmodifiableListView) return _queue;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_queue);
}

/// Index of the active item in [queue], or `-1` when empty.
@override@JsonKey() final  int currentIndex;
/// High-level playback lifecycle status.
@override@JsonKey() final  SctvPlaybackStatus status;
/// Active playback position.
@override@JsonKey() final  Duration position;
/// Total duration of the active clip.
@override@JsonKey() final  Duration duration;
/// Furthest buffered position of the active clip.
@override@JsonKey() final  Duration bufferedPosition;
/// Quality tier currently loaded or requested.
@override@JsonKey() final  DownloadQuality activeQuality;
/// User-facing badge label (for example, `原画`, `标清 · 已离线`).
@override@JsonKey() final  String qualityBadgeLabel;
/// Whether the active stream is currently reading from a verified local file.
@override@JsonKey() final  bool isPlayingOfflineFile;
/// Active playback speed multiplier (may reflect temporary 2.0x long-press).
@override@JsonKey() final  double speed;
/// Independent preference controlling whether opening/switching clips plays automatically.
@override@JsonKey() final  bool autoPlay;
/// Independent preference controlling whether natural completion advances and plays.
@override@JsonKey() final  bool autoPlayNext;
/// Whether native Picture-in-Picture is supported in the current view/state.
@override@JsonKey() final  bool isPipSupported;
/// Whether Picture-in-Picture is currently active.
@override@JsonKey() final  bool isPipActive;
/// Optional dismissible resume hint (`已从 MM:SS 继续播放`).
@override final  String? resumeHint;
/// Seek position associated with [resumeHint].
@override final  Duration? resumeHintPosition;
/// Localized error message when [status] is [SctvPlaybackStatus.error].
@override final  String? errorMessage;

/// Create a copy of SctvPlaybackState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SctvPlaybackStateCopyWith<_SctvPlaybackState> get copyWith => __$SctvPlaybackStateCopyWithImpl<_SctvPlaybackState>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _SctvPlaybackState&&const DeepCollectionEquality().equals(other._queue, _queue)&&(identical(other.currentIndex, currentIndex) || other.currentIndex == currentIndex)&&(identical(other.status, status) || other.status == status)&&(identical(other.position, position) || other.position == position)&&(identical(other.duration, duration) || other.duration == duration)&&(identical(other.bufferedPosition, bufferedPosition) || other.bufferedPosition == bufferedPosition)&&(identical(other.activeQuality, activeQuality) || other.activeQuality == activeQuality)&&(identical(other.qualityBadgeLabel, qualityBadgeLabel) || other.qualityBadgeLabel == qualityBadgeLabel)&&(identical(other.isPlayingOfflineFile, isPlayingOfflineFile) || other.isPlayingOfflineFile == isPlayingOfflineFile)&&(identical(other.speed, speed) || other.speed == speed)&&(identical(other.autoPlay, autoPlay) || other.autoPlay == autoPlay)&&(identical(other.autoPlayNext, autoPlayNext) || other.autoPlayNext == autoPlayNext)&&(identical(other.isPipSupported, isPipSupported) || other.isPipSupported == isPipSupported)&&(identical(other.isPipActive, isPipActive) || other.isPipActive == isPipActive)&&(identical(other.resumeHint, resumeHint) || other.resumeHint == resumeHint)&&(identical(other.resumeHintPosition, resumeHintPosition) || other.resumeHintPosition == resumeHintPosition)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage));
}


@override
int get hashCode => Object.hash(runtimeType,const DeepCollectionEquality().hash(_queue),currentIndex,status,position,duration,bufferedPosition,activeQuality,qualityBadgeLabel,isPlayingOfflineFile,speed,autoPlay,autoPlayNext,isPipSupported,isPipActive,resumeHint,resumeHintPosition,errorMessage);

@override
String toString() {
  return 'SctvPlaybackState(queue: $queue, currentIndex: $currentIndex, status: $status, position: $position, duration: $duration, bufferedPosition: $bufferedPosition, activeQuality: $activeQuality, qualityBadgeLabel: $qualityBadgeLabel, isPlayingOfflineFile: $isPlayingOfflineFile, speed: $speed, autoPlay: $autoPlay, autoPlayNext: $autoPlayNext, isPipSupported: $isPipSupported, isPipActive: $isPipActive, resumeHint: $resumeHint, resumeHintPosition: $resumeHintPosition, errorMessage: $errorMessage)';
}


}

/// @nodoc
abstract mixin class _$SctvPlaybackStateCopyWith<$Res> implements $SctvPlaybackStateCopyWith<$Res> {
  factory _$SctvPlaybackStateCopyWith(_SctvPlaybackState value, $Res Function(_SctvPlaybackState) _then) = __$SctvPlaybackStateCopyWithImpl;
@override @useResult
$Res call({
 List<SctvPlaybackItem> queue, int currentIndex, SctvPlaybackStatus status, Duration position, Duration duration, Duration bufferedPosition, DownloadQuality activeQuality, String qualityBadgeLabel, bool isPlayingOfflineFile, double speed, bool autoPlay, bool autoPlayNext, bool isPipSupported, bool isPipActive, String? resumeHint, Duration? resumeHintPosition, String? errorMessage
});




}
/// @nodoc
class __$SctvPlaybackStateCopyWithImpl<$Res>
    implements _$SctvPlaybackStateCopyWith<$Res> {
  __$SctvPlaybackStateCopyWithImpl(this._self, this._then);

  final _SctvPlaybackState _self;
  final $Res Function(_SctvPlaybackState) _then;

/// Create a copy of SctvPlaybackState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? queue = null,Object? currentIndex = null,Object? status = null,Object? position = null,Object? duration = null,Object? bufferedPosition = null,Object? activeQuality = null,Object? qualityBadgeLabel = null,Object? isPlayingOfflineFile = null,Object? speed = null,Object? autoPlay = null,Object? autoPlayNext = null,Object? isPipSupported = null,Object? isPipActive = null,Object? resumeHint = freezed,Object? resumeHintPosition = freezed,Object? errorMessage = freezed,}) {
  return _then(_SctvPlaybackState(
queue: null == queue ? _self._queue : queue // ignore: cast_nullable_to_non_nullable
as List<SctvPlaybackItem>,currentIndex: null == currentIndex ? _self.currentIndex : currentIndex // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as SctvPlaybackStatus,position: null == position ? _self.position : position // ignore: cast_nullable_to_non_nullable
as Duration,duration: null == duration ? _self.duration : duration // ignore: cast_nullable_to_non_nullable
as Duration,bufferedPosition: null == bufferedPosition ? _self.bufferedPosition : bufferedPosition // ignore: cast_nullable_to_non_nullable
as Duration,activeQuality: null == activeQuality ? _self.activeQuality : activeQuality // ignore: cast_nullable_to_non_nullable
as DownloadQuality,qualityBadgeLabel: null == qualityBadgeLabel ? _self.qualityBadgeLabel : qualityBadgeLabel // ignore: cast_nullable_to_non_nullable
as String,isPlayingOfflineFile: null == isPlayingOfflineFile ? _self.isPlayingOfflineFile : isPlayingOfflineFile // ignore: cast_nullable_to_non_nullable
as bool,speed: null == speed ? _self.speed : speed // ignore: cast_nullable_to_non_nullable
as double,autoPlay: null == autoPlay ? _self.autoPlay : autoPlay // ignore: cast_nullable_to_non_nullable
as bool,autoPlayNext: null == autoPlayNext ? _self.autoPlayNext : autoPlayNext // ignore: cast_nullable_to_non_nullable
as bool,isPipSupported: null == isPipSupported ? _self.isPipSupported : isPipSupported // ignore: cast_nullable_to_non_nullable
as bool,isPipActive: null == isPipActive ? _self.isPipActive : isPipActive // ignore: cast_nullable_to_non_nullable
as bool,resumeHint: freezed == resumeHint ? _self.resumeHint : resumeHint // ignore: cast_nullable_to_non_nullable
as String?,resumeHintPosition: freezed == resumeHintPosition ? _self.resumeHintPosition : resumeHintPosition // ignore: cast_nullable_to_non_nullable
as Duration?,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
