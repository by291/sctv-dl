// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'watch_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$WatchState {

/// True while initial archive metadata or offline queue is loading.
 bool get isLoading;/// True while switching broadcast dates or editions over existing content.
 bool get isLoadingEdition;/// True when launched via `offlineContentId` with zero network calls.
 bool get isOfflineMode;/// Localized fatal load error message when no fallback playback is available.
 String? get errorMessage;/// Parent programme identifier for the active online route.
 String get programmeId;/// Display name of the active programme.
 String get programmeName;/// Full broadcast archive index (null in offline mode or before hydration).
 BroadcastDateIndex? get dateIndex;/// Currently selected calendar broadcast date (`YYYY-MM-DD`).
 String? get selectedDate;/// Currently selected broadcast edition identifier.
 String? get selectedEditionId;/// Optional notice displayed when `dateFallback` snapped to an earlier date.
 String? get dateFallbackNotice;/// Optional notice displayed when online metadata failed but a local file plays.
 String? get offlineFallbackNotice;/// Verified completed local download used when online archive loading fails.
 DownloadTaskRecord? get activeOfflineFallback;/// Episode/clip items belonging to the currently selected online edition.
 List<ProgrammeContent> get contents;/// Completed offline tasks powering Offline Watch Mode (`已下载视频`).
 List<DownloadTaskRecord> get offlineQueue;/// Whether contextual multi-select batch download mode is currently active.
 bool get isBatchSelecting;/// Playable `contentId`s currently selected for batch download.
 Set<String> get selectedBatchContentIds;
/// Create a copy of WatchState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WatchStateCopyWith<WatchState> get copyWith => _$WatchStateCopyWithImpl<WatchState>(this as WatchState, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WatchState&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.isLoadingEdition, isLoadingEdition) || other.isLoadingEdition == isLoadingEdition)&&(identical(other.isOfflineMode, isOfflineMode) || other.isOfflineMode == isOfflineMode)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateIndex, dateIndex) || other.dateIndex == dateIndex)&&(identical(other.selectedDate, selectedDate) || other.selectedDate == selectedDate)&&(identical(other.selectedEditionId, selectedEditionId) || other.selectedEditionId == selectedEditionId)&&(identical(other.dateFallbackNotice, dateFallbackNotice) || other.dateFallbackNotice == dateFallbackNotice)&&(identical(other.offlineFallbackNotice, offlineFallbackNotice) || other.offlineFallbackNotice == offlineFallbackNotice)&&(identical(other.activeOfflineFallback, activeOfflineFallback) || other.activeOfflineFallback == activeOfflineFallback)&&const DeepCollectionEquality().equals(other.contents, contents)&&const DeepCollectionEquality().equals(other.offlineQueue, offlineQueue)&&(identical(other.isBatchSelecting, isBatchSelecting) || other.isBatchSelecting == isBatchSelecting)&&const DeepCollectionEquality().equals(other.selectedBatchContentIds, selectedBatchContentIds));
}


@override
int get hashCode => Object.hash(runtimeType,isLoading,isLoadingEdition,isOfflineMode,errorMessage,programmeId,programmeName,dateIndex,selectedDate,selectedEditionId,dateFallbackNotice,offlineFallbackNotice,activeOfflineFallback,const DeepCollectionEquality().hash(contents),const DeepCollectionEquality().hash(offlineQueue),isBatchSelecting,const DeepCollectionEquality().hash(selectedBatchContentIds));

@override
String toString() {
  return 'WatchState(isLoading: $isLoading, isLoadingEdition: $isLoadingEdition, isOfflineMode: $isOfflineMode, errorMessage: $errorMessage, programmeId: $programmeId, programmeName: $programmeName, dateIndex: $dateIndex, selectedDate: $selectedDate, selectedEditionId: $selectedEditionId, dateFallbackNotice: $dateFallbackNotice, offlineFallbackNotice: $offlineFallbackNotice, activeOfflineFallback: $activeOfflineFallback, contents: $contents, offlineQueue: $offlineQueue, isBatchSelecting: $isBatchSelecting, selectedBatchContentIds: $selectedBatchContentIds)';
}


}

/// @nodoc
abstract mixin class $WatchStateCopyWith<$Res>  {
  factory $WatchStateCopyWith(WatchState value, $Res Function(WatchState) _then) = _$WatchStateCopyWithImpl;
@useResult
$Res call({
 bool isLoading, bool isLoadingEdition, bool isOfflineMode, String? errorMessage, String programmeId, String programmeName, BroadcastDateIndex? dateIndex, String? selectedDate, String? selectedEditionId, String? dateFallbackNotice, String? offlineFallbackNotice, DownloadTaskRecord? activeOfflineFallback, List<ProgrammeContent> contents, List<DownloadTaskRecord> offlineQueue, bool isBatchSelecting, Set<String> selectedBatchContentIds
});


$DownloadTaskRecordCopyWith<$Res>? get activeOfflineFallback;

}
/// @nodoc
class _$WatchStateCopyWithImpl<$Res>
    implements $WatchStateCopyWith<$Res> {
  _$WatchStateCopyWithImpl(this._self, this._then);

  final WatchState _self;
  final $Res Function(WatchState) _then;

/// Create a copy of WatchState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? isLoading = null,Object? isLoadingEdition = null,Object? isOfflineMode = null,Object? errorMessage = freezed,Object? programmeId = null,Object? programmeName = null,Object? dateIndex = freezed,Object? selectedDate = freezed,Object? selectedEditionId = freezed,Object? dateFallbackNotice = freezed,Object? offlineFallbackNotice = freezed,Object? activeOfflineFallback = freezed,Object? contents = null,Object? offlineQueue = null,Object? isBatchSelecting = null,Object? selectedBatchContentIds = null,}) {
  return _then(_self.copyWith(
isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,isLoadingEdition: null == isLoadingEdition ? _self.isLoadingEdition : isLoadingEdition // ignore: cast_nullable_to_non_nullable
as bool,isOfflineMode: null == isOfflineMode ? _self.isOfflineMode : isOfflineMode // ignore: cast_nullable_to_non_nullable
as bool,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateIndex: freezed == dateIndex ? _self.dateIndex : dateIndex // ignore: cast_nullable_to_non_nullable
as BroadcastDateIndex?,selectedDate: freezed == selectedDate ? _self.selectedDate : selectedDate // ignore: cast_nullable_to_non_nullable
as String?,selectedEditionId: freezed == selectedEditionId ? _self.selectedEditionId : selectedEditionId // ignore: cast_nullable_to_non_nullable
as String?,dateFallbackNotice: freezed == dateFallbackNotice ? _self.dateFallbackNotice : dateFallbackNotice // ignore: cast_nullable_to_non_nullable
as String?,offlineFallbackNotice: freezed == offlineFallbackNotice ? _self.offlineFallbackNotice : offlineFallbackNotice // ignore: cast_nullable_to_non_nullable
as String?,activeOfflineFallback: freezed == activeOfflineFallback ? _self.activeOfflineFallback : activeOfflineFallback // ignore: cast_nullable_to_non_nullable
as DownloadTaskRecord?,contents: null == contents ? _self.contents : contents // ignore: cast_nullable_to_non_nullable
as List<ProgrammeContent>,offlineQueue: null == offlineQueue ? _self.offlineQueue : offlineQueue // ignore: cast_nullable_to_non_nullable
as List<DownloadTaskRecord>,isBatchSelecting: null == isBatchSelecting ? _self.isBatchSelecting : isBatchSelecting // ignore: cast_nullable_to_non_nullable
as bool,selectedBatchContentIds: null == selectedBatchContentIds ? _self.selectedBatchContentIds : selectedBatchContentIds // ignore: cast_nullable_to_non_nullable
as Set<String>,
  ));
}
/// Create a copy of WatchState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$DownloadTaskRecordCopyWith<$Res>? get activeOfflineFallback {
    if (_self.activeOfflineFallback == null) {
    return null;
  }

  return $DownloadTaskRecordCopyWith<$Res>(_self.activeOfflineFallback!, (value) {
    return _then(_self.copyWith(activeOfflineFallback: value));
  });
}
}


/// Adds pattern-matching-related methods to [WatchState].
extension WatchStatePatterns on WatchState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WatchState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WatchState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WatchState value)  $default,){
final _that = this;
switch (_that) {
case _WatchState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WatchState value)?  $default,){
final _that = this;
switch (_that) {
case _WatchState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool isLoading,  bool isLoadingEdition,  bool isOfflineMode,  String? errorMessage,  String programmeId,  String programmeName,  BroadcastDateIndex? dateIndex,  String? selectedDate,  String? selectedEditionId,  String? dateFallbackNotice,  String? offlineFallbackNotice,  DownloadTaskRecord? activeOfflineFallback,  List<ProgrammeContent> contents,  List<DownloadTaskRecord> offlineQueue,  bool isBatchSelecting,  Set<String> selectedBatchContentIds)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WatchState() when $default != null:
return $default(_that.isLoading,_that.isLoadingEdition,_that.isOfflineMode,_that.errorMessage,_that.programmeId,_that.programmeName,_that.dateIndex,_that.selectedDate,_that.selectedEditionId,_that.dateFallbackNotice,_that.offlineFallbackNotice,_that.activeOfflineFallback,_that.contents,_that.offlineQueue,_that.isBatchSelecting,_that.selectedBatchContentIds);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool isLoading,  bool isLoadingEdition,  bool isOfflineMode,  String? errorMessage,  String programmeId,  String programmeName,  BroadcastDateIndex? dateIndex,  String? selectedDate,  String? selectedEditionId,  String? dateFallbackNotice,  String? offlineFallbackNotice,  DownloadTaskRecord? activeOfflineFallback,  List<ProgrammeContent> contents,  List<DownloadTaskRecord> offlineQueue,  bool isBatchSelecting,  Set<String> selectedBatchContentIds)  $default,) {final _that = this;
switch (_that) {
case _WatchState():
return $default(_that.isLoading,_that.isLoadingEdition,_that.isOfflineMode,_that.errorMessage,_that.programmeId,_that.programmeName,_that.dateIndex,_that.selectedDate,_that.selectedEditionId,_that.dateFallbackNotice,_that.offlineFallbackNotice,_that.activeOfflineFallback,_that.contents,_that.offlineQueue,_that.isBatchSelecting,_that.selectedBatchContentIds);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool isLoading,  bool isLoadingEdition,  bool isOfflineMode,  String? errorMessage,  String programmeId,  String programmeName,  BroadcastDateIndex? dateIndex,  String? selectedDate,  String? selectedEditionId,  String? dateFallbackNotice,  String? offlineFallbackNotice,  DownloadTaskRecord? activeOfflineFallback,  List<ProgrammeContent> contents,  List<DownloadTaskRecord> offlineQueue,  bool isBatchSelecting,  Set<String> selectedBatchContentIds)?  $default,) {final _that = this;
switch (_that) {
case _WatchState() when $default != null:
return $default(_that.isLoading,_that.isLoadingEdition,_that.isOfflineMode,_that.errorMessage,_that.programmeId,_that.programmeName,_that.dateIndex,_that.selectedDate,_that.selectedEditionId,_that.dateFallbackNotice,_that.offlineFallbackNotice,_that.activeOfflineFallback,_that.contents,_that.offlineQueue,_that.isBatchSelecting,_that.selectedBatchContentIds);case _:
  return null;

}
}

}

/// @nodoc


class _WatchState extends WatchState {
  const _WatchState({this.isLoading = true, this.isLoadingEdition = false, this.isOfflineMode = false, this.errorMessage, this.programmeId = '', this.programmeName = '', this.dateIndex, this.selectedDate, this.selectedEditionId, this.dateFallbackNotice, this.offlineFallbackNotice, this.activeOfflineFallback, final  List<ProgrammeContent> contents = const <ProgrammeContent>[], final  List<DownloadTaskRecord> offlineQueue = const <DownloadTaskRecord>[], this.isBatchSelecting = false, final  Set<String> selectedBatchContentIds = const <String>{}}): _contents = contents,_offlineQueue = offlineQueue,_selectedBatchContentIds = selectedBatchContentIds,super._();
  

/// True while initial archive metadata or offline queue is loading.
@override@JsonKey() final  bool isLoading;
/// True while switching broadcast dates or editions over existing content.
@override@JsonKey() final  bool isLoadingEdition;
/// True when launched via `offlineContentId` with zero network calls.
@override@JsonKey() final  bool isOfflineMode;
/// Localized fatal load error message when no fallback playback is available.
@override final  String? errorMessage;
/// Parent programme identifier for the active online route.
@override@JsonKey() final  String programmeId;
/// Display name of the active programme.
@override@JsonKey() final  String programmeName;
/// Full broadcast archive index (null in offline mode or before hydration).
@override final  BroadcastDateIndex? dateIndex;
/// Currently selected calendar broadcast date (`YYYY-MM-DD`).
@override final  String? selectedDate;
/// Currently selected broadcast edition identifier.
@override final  String? selectedEditionId;
/// Optional notice displayed when `dateFallback` snapped to an earlier date.
@override final  String? dateFallbackNotice;
/// Optional notice displayed when online metadata failed but a local file plays.
@override final  String? offlineFallbackNotice;
/// Verified completed local download used when online archive loading fails.
@override final  DownloadTaskRecord? activeOfflineFallback;
/// Episode/clip items belonging to the currently selected online edition.
 final  List<ProgrammeContent> _contents;
/// Episode/clip items belonging to the currently selected online edition.
@override@JsonKey() List<ProgrammeContent> get contents {
  if (_contents is EqualUnmodifiableListView) return _contents;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_contents);
}

/// Completed offline tasks powering Offline Watch Mode (`已下载视频`).
 final  List<DownloadTaskRecord> _offlineQueue;
/// Completed offline tasks powering Offline Watch Mode (`已下载视频`).
@override@JsonKey() List<DownloadTaskRecord> get offlineQueue {
  if (_offlineQueue is EqualUnmodifiableListView) return _offlineQueue;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_offlineQueue);
}

/// Whether contextual multi-select batch download mode is currently active.
@override@JsonKey() final  bool isBatchSelecting;
/// Playable `contentId`s currently selected for batch download.
 final  Set<String> _selectedBatchContentIds;
/// Playable `contentId`s currently selected for batch download.
@override@JsonKey() Set<String> get selectedBatchContentIds {
  if (_selectedBatchContentIds is EqualUnmodifiableSetView) return _selectedBatchContentIds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_selectedBatchContentIds);
}


/// Create a copy of WatchState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WatchStateCopyWith<_WatchState> get copyWith => __$WatchStateCopyWithImpl<_WatchState>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _WatchState&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.isLoadingEdition, isLoadingEdition) || other.isLoadingEdition == isLoadingEdition)&&(identical(other.isOfflineMode, isOfflineMode) || other.isOfflineMode == isOfflineMode)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.programmeId, programmeId) || other.programmeId == programmeId)&&(identical(other.programmeName, programmeName) || other.programmeName == programmeName)&&(identical(other.dateIndex, dateIndex) || other.dateIndex == dateIndex)&&(identical(other.selectedDate, selectedDate) || other.selectedDate == selectedDate)&&(identical(other.selectedEditionId, selectedEditionId) || other.selectedEditionId == selectedEditionId)&&(identical(other.dateFallbackNotice, dateFallbackNotice) || other.dateFallbackNotice == dateFallbackNotice)&&(identical(other.offlineFallbackNotice, offlineFallbackNotice) || other.offlineFallbackNotice == offlineFallbackNotice)&&(identical(other.activeOfflineFallback, activeOfflineFallback) || other.activeOfflineFallback == activeOfflineFallback)&&const DeepCollectionEquality().equals(other._contents, _contents)&&const DeepCollectionEquality().equals(other._offlineQueue, _offlineQueue)&&(identical(other.isBatchSelecting, isBatchSelecting) || other.isBatchSelecting == isBatchSelecting)&&const DeepCollectionEquality().equals(other._selectedBatchContentIds, _selectedBatchContentIds));
}


@override
int get hashCode => Object.hash(runtimeType,isLoading,isLoadingEdition,isOfflineMode,errorMessage,programmeId,programmeName,dateIndex,selectedDate,selectedEditionId,dateFallbackNotice,offlineFallbackNotice,activeOfflineFallback,const DeepCollectionEquality().hash(_contents),const DeepCollectionEquality().hash(_offlineQueue),isBatchSelecting,const DeepCollectionEquality().hash(_selectedBatchContentIds));

@override
String toString() {
  return 'WatchState(isLoading: $isLoading, isLoadingEdition: $isLoadingEdition, isOfflineMode: $isOfflineMode, errorMessage: $errorMessage, programmeId: $programmeId, programmeName: $programmeName, dateIndex: $dateIndex, selectedDate: $selectedDate, selectedEditionId: $selectedEditionId, dateFallbackNotice: $dateFallbackNotice, offlineFallbackNotice: $offlineFallbackNotice, activeOfflineFallback: $activeOfflineFallback, contents: $contents, offlineQueue: $offlineQueue, isBatchSelecting: $isBatchSelecting, selectedBatchContentIds: $selectedBatchContentIds)';
}


}

/// @nodoc
abstract mixin class _$WatchStateCopyWith<$Res> implements $WatchStateCopyWith<$Res> {
  factory _$WatchStateCopyWith(_WatchState value, $Res Function(_WatchState) _then) = __$WatchStateCopyWithImpl;
@override @useResult
$Res call({
 bool isLoading, bool isLoadingEdition, bool isOfflineMode, String? errorMessage, String programmeId, String programmeName, BroadcastDateIndex? dateIndex, String? selectedDate, String? selectedEditionId, String? dateFallbackNotice, String? offlineFallbackNotice, DownloadTaskRecord? activeOfflineFallback, List<ProgrammeContent> contents, List<DownloadTaskRecord> offlineQueue, bool isBatchSelecting, Set<String> selectedBatchContentIds
});


@override $DownloadTaskRecordCopyWith<$Res>? get activeOfflineFallback;

}
/// @nodoc
class __$WatchStateCopyWithImpl<$Res>
    implements _$WatchStateCopyWith<$Res> {
  __$WatchStateCopyWithImpl(this._self, this._then);

  final _WatchState _self;
  final $Res Function(_WatchState) _then;

/// Create a copy of WatchState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? isLoading = null,Object? isLoadingEdition = null,Object? isOfflineMode = null,Object? errorMessage = freezed,Object? programmeId = null,Object? programmeName = null,Object? dateIndex = freezed,Object? selectedDate = freezed,Object? selectedEditionId = freezed,Object? dateFallbackNotice = freezed,Object? offlineFallbackNotice = freezed,Object? activeOfflineFallback = freezed,Object? contents = null,Object? offlineQueue = null,Object? isBatchSelecting = null,Object? selectedBatchContentIds = null,}) {
  return _then(_WatchState(
isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,isLoadingEdition: null == isLoadingEdition ? _self.isLoadingEdition : isLoadingEdition // ignore: cast_nullable_to_non_nullable
as bool,isOfflineMode: null == isOfflineMode ? _self.isOfflineMode : isOfflineMode // ignore: cast_nullable_to_non_nullable
as bool,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,programmeId: null == programmeId ? _self.programmeId : programmeId // ignore: cast_nullable_to_non_nullable
as String,programmeName: null == programmeName ? _self.programmeName : programmeName // ignore: cast_nullable_to_non_nullable
as String,dateIndex: freezed == dateIndex ? _self.dateIndex : dateIndex // ignore: cast_nullable_to_non_nullable
as BroadcastDateIndex?,selectedDate: freezed == selectedDate ? _self.selectedDate : selectedDate // ignore: cast_nullable_to_non_nullable
as String?,selectedEditionId: freezed == selectedEditionId ? _self.selectedEditionId : selectedEditionId // ignore: cast_nullable_to_non_nullable
as String?,dateFallbackNotice: freezed == dateFallbackNotice ? _self.dateFallbackNotice : dateFallbackNotice // ignore: cast_nullable_to_non_nullable
as String?,offlineFallbackNotice: freezed == offlineFallbackNotice ? _self.offlineFallbackNotice : offlineFallbackNotice // ignore: cast_nullable_to_non_nullable
as String?,activeOfflineFallback: freezed == activeOfflineFallback ? _self.activeOfflineFallback : activeOfflineFallback // ignore: cast_nullable_to_non_nullable
as DownloadTaskRecord?,contents: null == contents ? _self._contents : contents // ignore: cast_nullable_to_non_nullable
as List<ProgrammeContent>,offlineQueue: null == offlineQueue ? _self._offlineQueue : offlineQueue // ignore: cast_nullable_to_non_nullable
as List<DownloadTaskRecord>,isBatchSelecting: null == isBatchSelecting ? _self.isBatchSelecting : isBatchSelecting // ignore: cast_nullable_to_non_nullable
as bool,selectedBatchContentIds: null == selectedBatchContentIds ? _self._selectedBatchContentIds : selectedBatchContentIds // ignore: cast_nullable_to_non_nullable
as Set<String>,
  ));
}

/// Create a copy of WatchState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$DownloadTaskRecordCopyWith<$Res>? get activeOfflineFallback {
    if (_self.activeOfflineFallback == null) {
    return null;
  }

  return $DownloadTaskRecordCopyWith<$Res>(_self.activeOfflineFallback!, (value) {
    return _then(_self.copyWith(activeOfflineFallback: value));
  });
}
}

// dart format on
