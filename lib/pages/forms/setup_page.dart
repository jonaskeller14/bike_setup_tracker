import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n/adjustment_value_text.dart';
import '../../l10n/entity_names.dart';
import '../../l10n/enum_labels.dart';
import '../../l10n/l10n.dart';
import '../../models/adjustment/adjustment.dart';
import '../../models/app_settings.dart';
import '../../models/attachment.dart';
import '../../models/bike.dart';
import '../../models/component/component.dart';
import '../../models/component/setup_guide.dart';
import '../../models/context/context_place.dart';
import '../../models/context/context_position.dart';
import '../../models/context/context_weather.dart';
import '../../models/feedback/test_session.dart';
import '../../models/feedback/test_session_method.dart';
import '../../models/person.dart';
import '../../models/setup.dart';
import '../../models/strava/strava_activity.dart';
import '../../repositories/app_repository.dart';
import '../../repositories/component_catalog_repository.dart';
import '../../services/address_service.dart';
import '../../services/attachment_storage_service.dart';
import '../../services/elevation_service.dart';
import '../../services/location_service.dart';
import '../../services/pressure_drift_service.dart';
import '../../services/setup_resolution_service.dart';
import '../../services/test_session_service.dart';
import '../../services/weather_service.dart';
import '../../theme.dart';
import '../../utils/adjustment_presets.dart';
import '../../utils/adjustment_role.dart';
import '../../utils/attachment_actions.dart';
import '../../utils/automation_ids.dart';
import '../../utils/guide_details_actions.dart';
import '../../utils/setup_guide_actions.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/attachment_strip.dart';
import '../../widgets/chips/utils.dart';
import '../../widgets/dialogs/confirmation.dart';
import '../../widgets/dialogs/discard_changes.dart';
import '../../widgets/items/test_session_scope_card.dart';
import '../../widgets/pressure_drift_card.dart';
import '../../widgets/setup_guide_card.dart';
import '../../widgets/setup_guide_scope.dart';
import '../../widgets/setup_guide_status.dart';
import '../../widgets/setup_page_tab_bike.dart';
import '../../widgets/setup_page_tab_person.dart';
import '../../widgets/sheets/set_condition.dart';
import '../../widgets/sheets/set_location_place.dart';
import '../../widgets/sheets/set_tags.dart';
import '../../widgets/sheets/set_weather.dart';
import '../../widgets/sticky_section.dart';

enum SetupPageMode {
  add,
  edit,
  restore,
  nextRun,  // only the adjustments of the session can be changed
}

class SetupPage extends StatefulWidget {
  final Setup? setup;
  final SetupPageMode mode;
  final DateTime? initialDateTimeUtc;
  final DateTime? initialDateTimeLocal;
  final Bike? initialBike;
  final bool openRiderTab;
  final TestSession? session;

  const SetupPage._({
    super.key,
    this.setup,
    required this.mode,
    this.initialDateTimeUtc,
    this.initialDateTimeLocal,
    this.initialBike,
    this.openRiderTab = false,
    this.session,
  });

  factory SetupPage.add({
    Key? key,
    DateTime? initialDateTimeUtc,
    DateTime? initialDateTimeLocal,
    Bike? initialBike,
    bool openRiderTab = false,
  }) =>
      SetupPage._(
        key: key,
        mode: SetupPageMode.add,
        initialDateTimeUtc: initialDateTimeUtc,
        initialDateTimeLocal: initialDateTimeLocal,
        initialBike: initialBike,
        openRiderTab: openRiderTab,
      );

  factory SetupPage.addFromStravaActivity({
    Key? key, 
    required BuildContext context,
    required StravaActivity stravaActivity,
  }) {
    final appRepository = context.read<AppRepository>();
    final bike = appRepository.bikes.values.firstWhereOrNull((b) => b.stravaGear == stravaActivity.gearId);
    
    return SetupPage._(
      key: key, 
      mode: SetupPageMode.add, 
      initialDateTimeUtc: stravaActivity.startDate,
      initialDateTimeLocal: stravaActivity.startDateLocal,
      initialBike: bike,
    );
  }

  factory SetupPage.edit({Key? key, required Setup setup}) => 
    SetupPage._(key: key, setup: setup, mode: SetupPageMode.edit);

  factory SetupPage.restore({Key? key, required Setup setup}) => 
    SetupPage._(key: key, setup: setup, mode: SetupPageMode.restore);

  /// [run] is the unsaved copy to start from, see [TestSessionService.run].
  factory SetupPage.nextRun({Key? key, required Setup run, required TestSession session}) =>
    SetupPage._(key: key, setup: run, mode: SetupPageMode.nextRun, session: session);
  
  @override
  State<SetupPage> createState() => _SetupPageState();
}
    
class _SetupPageState extends State<SetupPage> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _bikeTabKey = GlobalKey();
  final _personTabKey = GlobalKey();
  bool _formHasChanges = false;
  late TextEditingController _nameController;
  late TextEditingController _notesController;
  late TabController _tabController;
  int? _tabControllerLength;
  int _tabIndex = 0;
  Set<String> _tags = {};
  Set<String> _initialTags = {};
  late bool _isBookmarked;
  late bool _initialIsBookmarked;
  late String _bike;
  late String _initialBike;
  String? get _person => context.read<AppRepository>().bikes[_bike]?.person;
  late String? _initialPerson;
  String? _linkedPerson;
    
  List<Attachment> _attachments = [];
  List<Attachment> _initialAttachments = [];
  String? _attachmentsDirPath;
  final List<Attachment> _importedAttachments = [];
  bool _importingAttachments = false;
  List<Attachment>? _savedAttachments;

  late DateTime _selectedDateTimeUtc;
  late DateTime _initialDateTimeUtc;
  late DateTime _selectedDateTimeLocal;
  late DateTime _initialDateTimeLocal;

  final Map<String, AdjustmentValue> _bikeAdjustmentValues = {};
  final Map<String, AdjustmentValue> _personAdjustmentValues = {};
  final Map<String, AdjustmentValue> _initialBikeAdjustmentValues = {};
  final Map<String, AdjustmentValue> _initialPersonAdjustmentValues = {};
  final Map<String, AdjustmentValue> _previousBikeAdjustmentValues = {};
  final Map<String, AdjustmentValue> _previousPersonAdjustmentValues = {};
  final Map<String, AdjustmentValue> _danglingBikeAdjustmentValues = {};
  final Map<String, AdjustmentValue> _danglingPersonAdjustmentValues = {};

  Map<String, AdjustmentProvenance>? _pressureDriftProvenance;
  final Set<String> _setNowIds = {};
  Set<String> _initialSetNowIds = {};

  /// Bumped on every adjustment value change, so the setup guide card follows
  /// the values (and the riding weight) as they are entered.
  final ValueNotifier<int> _adjustmentValuesRevision = ValueNotifier(0);

  /// Bumped when values are written from outside the bike tab's fields (the
  /// setup guide, a reset to the previous values), so they re-read them.
  int _bikeValuesRevision = 0;

  final Map<String, ({AdjustmentValue applied, AdjustmentValue? previous})> _guideUndo = {};

  /// Bumped when values are written from outside the rider tab's fields (the
  /// setup guide card's riding weight, a reset), so they re-read them.
  int _personValuesRevision = 0;

  /// A riding weight in kg entered on the setup guide card where the rider has
  /// no riding-weight attribute; only used for the recommendations.
  double? _guideFallbackWeight;

  final LocationService _locationService = LocationService();
  final ElevationService _elevationService = createElevationService();
  final ValueNotifier<ContextPosition?> _currentLocation = ValueNotifier<ContextPosition?>(null);

  final AddressService _addressService = AddressService();
  final ValueNotifier<geo.Placemark?> _currentPlace = ValueNotifier<geo.Placemark?>(null);

  final WeatherService _weatherService = createWeatherService();
  final ValueNotifier<ContextWeather?> _currentWeather = ValueNotifier<ContextWeather?>(null);

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.setup?.name);
    _nameController.addListener(_changeListener);
    _notesController = TextEditingController(text: widget.setup?.notes);
    _notesController.addListener(_changeListener);

    final now = DateTime.now();
    _selectedDateTimeLocal = widget.setup?.datetimeLocal ?? widget.initialDateTimeLocal ?? now;
    _initialDateTimeLocal = _selectedDateTimeLocal;

    _selectedDateTimeUtc =
        widget.setup?.datetime.copyWith(isUtc: true) ??
        widget.initialDateTimeUtc?.copyWith(isUtc: true) ??
        _selectedDateTimeLocal.toUtc();
    _initialDateTimeUtc = _selectedDateTimeUtc;

    _currentLocation.value = widget.setup?.position;
    _currentPlace.value = widget.setup?.place;
    _currentWeather.value = widget.setup?.weather;

    final appRepository = context.read<AppRepository>();
    _tags.addAll(widget.setup?.tags ?? appRepository.filters.setup.tags);
    _initialTags = _tags;

    _isBookmarked = widget.setup?.isBookmarked ?? appRepository.filters.setup.bookmarkedOnly;
    _initialIsBookmarked = _isBookmarked;

    if (widget.mode == SetupPageMode.edit) _setNowIds.addAll(widget.setup?.setNowAdjustmentIds ?? const {});
    _initialSetNowIds = {..._setNowIds};

    _attachments =List.from(widget.setup?.attachments ?? []);
    _initialAttachments = List.from(_attachments);
    unawaited(_initAttachmentsDir());

    final bikes = appRepository.bikes;
    _initialBike = widget.setup?.bike ?? widget.initialBike?.id ?? appRepository.view.bikes.keys.firstOrNull ?? '';

    _initialPerson = widget.setup?.person ?? bikes[_initialBike]?.person;

    _onBikeChange(_initialBike);

    if (widget.setup == null || widget.mode == SetupPageMode.restore || widget.mode == SetupPageMode.nextRun) {
      unawaited(fetchLocationAddressWeather());
    }
  }

  /// The running session whose knobs limit what this run may change; null for a
  /// setup that isn't part of one (or whose session has ended).
  TestSession? get _runSession {
    final session = switch (widget.mode) {
      SetupPageMode.nextRun => widget.session,
      SetupPageMode.edit => context.read<AppRepository>().testSessions[widget.setup?.testSessionId],
      SetupPageMode.add || SetupPageMode.restore => null,
    };
    return session != null && session.isRunning ? session : null;
  }

  /// The first run of a session that is only stored together with it.
  bool get _isFirstRun =>
      widget.mode == SetupPageMode.nextRun &&
      !context.read<AppRepository>().testSessions.containsKey(widget.session?.id);

  /// Adjustment ids a run shows; null shows all. A Compare run shows every
  /// adjustment, as all of them make up the candidate it copies.
  Set<String>? get _visibleIds {
    final session = _runSession;
    if (session == null || session.method is Tournament) return null;
    return session.adjustmentIds.toSet();
  }

  /// Whether a shown adjustment can't change: every one of a Compare run, which
  /// would no longer be its candidate, and the locked knobs of a next run. A
  /// lock holds for the next run, but a run recorded earlier may still correct
  /// the knob.
  bool _isReadOnly(String adjustmentId) {
    final session = _runSession;
    if (session == null) return false;
    if (session.method is Tournament) return true;
    return widget.mode == SetupPageMode.nextRun && session.locks.containsKey(adjustmentId);
  }

  Component _onlyVisible(Component component, Set<String> visible) =>
      component.copyWith(adjustments: component.adjustments.where((a) => visible.contains(a.id)).toList());

  /// A next run shows the rider tab only when the session tunes a rider attribute.
  bool get _showPersonTab {
    if (!context.read<AppSettings>().enablePerson) return false;
    final visible = _visibleIds;
    if (widget.mode != SetupPageMode.nextRun || visible == null) return true;
    final person = context.read<AppRepository>().persons[_person];
    return person?.adjustments.any((a) => visible.contains(a.id)) ?? false;
  }

  /// The span a run must be recorded in, so the runs and lock events of its
  /// session keep their order (see [TestSessionService.runWindow]); null
  /// outside a session and for the first run, which sets the start.
  ({DateTime after, DateTime? before})? get _runWindow {
    final appRepository = context.read<AppRepository>();
    final session = switch (widget.mode) {
      SetupPageMode.nextRun => widget.session,
      SetupPageMode.edit => appRepository.testSessions[widget.setup?.testSessionId],
      SetupPageMode.add || SetupPageMode.restore => null,
    };
    if (session == null || _isFirstRun) return null;
    return TestSessionService.runWindow(
      session,
      runs: appRepository.setupsInSession(session.id),
      runId: widget.mode == SetupPageMode.edit ? widget.setup?.id : null,
    );
  }

  bool _isOutsideRunWindow(DateTime dateTimeUtc) {
    final window = _runWindow;
    if (window == null) return false;
    final before = window.before;
    return !dateTimeUtc.isAfter(window.after) || (before != null && !dateTimeUtc.isBefore(before));
  }

  void _showRunOrderError() {
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.error(context, context.l10n.setupFormRunOrder),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final int newLength = 1 + (_showPersonTab ? 1 : 0);
    if (_tabControllerLength == null || _tabControllerLength != newLength) {
      final isFirstController = _tabControllerLength == null;
      if (!isFirstController) {
        _tabController.removeListener(_onTabIndexChanged);
        _tabController.dispose();
      }
      _tabControllerLength = newLength;
      _tabIndex = isFirstController && widget.openRiderTab && newLength > 1 ? 1 : 0;
      _tabController = TabController(
        initialIndex: _tabIndex,
        length: newLength,
        vsync: this,
      )..addListener(_onTabIndexChanged);
    }

    // The bike's rider can change while this page is open
    if (_linkedPerson != _person) {
      _linkedPerson = _person;
      _setPreviousAdjustmentValues();
      _setDanglingAdjustmentValues();
      _changeListener();
    }
  }

  void _setAdjustmentValuesFromPreviousAndInitialAdjustmentValues() {
    // ADD+EDIT SETUP
    _bikeAdjustmentValues.clear();
    _personAdjustmentValues.clear();

    _bikeAdjustmentValues.addAll(_previousBikeAdjustmentValues);
    // Person fields intentionally not pre-filled from previous history.
    // _previousPersonAdjustmentValues is used only for orange/green highlighting in the widget.

    if (widget.setup != null) {
      // EDIT / DUPLICATE
      _bikeAdjustmentValues.addAll(_initialBikeAdjustmentValues);
      _personAdjustmentValues.addAll(_initialPersonAdjustmentValues);
    }
  }

  void _setPreviousAdjustmentValues() {
    _setPressureDriftProvenance();
    _previousBikeAdjustmentValues.clear();
    _previousPersonAdjustmentValues.clear();

    final appRepository = context.read<AppRepository>();
    final bikeComponents = appRepository.components.values.where(
      (component) => appRepository.componentHierarchy.bikeAt(component.id, _selectedDateTimeUtc) == _bike,
    ).toList();

    
    // Use the centralized resolution service to get the cumulative global state up to our current date/time.
    // This correctly handles chronological inheritance and component transfers across different bikes.
    final historicalState = SetupResolutionService.resolveHistoricalStateAt(
      datetime: _selectedDateTimeUtc,
      setups: appRepository.setups.values,
      persons: appRepository.persons,
      excludedSetupId: widget.mode == SetupPageMode.edit ? widget.setup?.id : null,
    );

    // 1. Resolve Bike Adjustments
    for (final bikeComponent in bikeComponents) {
      for (final adj in bikeComponent.adjustments) {
        if (historicalState.containsKey(adj.id)) {
          _previousBikeAdjustmentValues[adj.id] = historicalState[adj.id]!;
        }
      }
    }

    // 2. Resolve Person Adjustments
    if (_person != null) {
      final person = appRepository.persons[_person];
      if (person != null) {
        for (final adj in person.adjustments) {
          if (historicalState.containsKey(adj.id)) {
             _previousPersonAdjustmentValues[adj.id] = historicalState[adj.id]!;
          }
        }
      }
    }
  }

  void _setPressureDriftProvenance() {
    final isAddOrEdit = widget.mode == SetupPageMode.add || widget.mode == SetupPageMode.edit;
    if (!isAddOrEdit || !context.read<AppSettings>().enablePressureAssistant) {
      _pressureDriftProvenance = null;
      return;
    }
    _pressureDriftProvenance = SetupResolutionService.resolveHistoricalProvenanceAt(
      datetime: _selectedDateTimeUtc,
      setups: context.read<AppRepository>().setups.values,
      excludedSetupId: widget.mode == SetupPageMode.edit ? widget.setup?.id : null,
    );
  }

  void _setInitialAdjustmentValues() {
    if (widget.setup == null) {
      // ADD SETUP
      _initialBikeAdjustmentValues.clear();
      _initialBikeAdjustmentValues.addAll(_previousBikeAdjustmentValues);

      _initialPersonAdjustmentValues.clear();
    } else {
      // EDIT / DUPLIATE SETUP
      _initialBikeAdjustmentValues.clear();
      _initialBikeAdjustmentValues.addAll(widget.setup!.bikeAdjustmentValues);

      _initialPersonAdjustmentValues.clear();
      _initialPersonAdjustmentValues.addAll(widget.setup!.personAdjustmentValues);
    }
  }

  void _setDanglingAdjustmentValues() {
    if (widget.setup == null) return;

    final appRepository = context.read<AppRepository>();
    final bikeComponents = appRepository.components.values.where(
      (component) => appRepository.componentHierarchy.bikeAt(component.id, _selectedDateTimeUtc) == _bike,
    ).toList();
    
    _danglingBikeAdjustmentValues.clear();
    _danglingBikeAdjustmentValues.addAll(_bikeAdjustmentValues);
    for (final bikeComponent in bikeComponents) {
      for (final bikeComponentAdj in bikeComponent.adjustments) {
        _danglingBikeAdjustmentValues.remove(bikeComponentAdj.id);
      }
    }
    
    final persons = appRepository.persons;
    _danglingPersonAdjustmentValues.clear();
    _danglingPersonAdjustmentValues.addAll(_personAdjustmentValues);
    for (final personAdj in persons[_person]?.adjustments ?? []) {
      _danglingPersonAdjustmentValues.remove(personAdj.id);
    }
  }

  void _onBikeChange (String? newBike) {
    if (newBike == null) return;
    final appRepository = context.read<AppRepository>();
    final bikes = appRepository.bikes;

    setState(() {
      _bike = newBike;
      _linkedPerson = bikes[_bike]?.person;
      _setPreviousAdjustmentValues();
      _setInitialAdjustmentValues();
      _setAdjustmentValuesFromPreviousAndInitialAdjustmentValues();
      _setDanglingAdjustmentValues();
    });
    _changeListener();
    unawaited(_loadSetupGuides());
  }

  /// Loads the catalog of the bike's linked components, so the setup guide
  /// card appears once their guides are there.
  Future<void> _loadSetupGuides() async {
    if (!context.read<AppSettings>().enableSetupGuides) return;
    final appRepository = context.read<AppRepository>();
    final catalog = context.read<ComponentCatalogRepository>();
    final presets = appRepository.components.values
        .where((component) => appRepository.componentHierarchy.bikeAt(component.id, _selectedDateTimeUtc) == _bike)
        .map((component) => component.preset)
        .nonNulls;
    if (presets.every((preset) => catalog.loadedPreset(preset) != null)) return;
    try {
      await Future.wait(presets.map(catalog.resolve));
    } catch (_) {
      return; // No card without the catalog.
    }
    if (mounted) setState(() {});
  }

  Future<void> fetchLocationAddressWeather() async {
    final coordinatesChanged = await updateLocation();
    if (!coordinatesChanged) return;

    unawaited(updateWeather());
    unawaited(updateAddress());
  }

  Future<bool> updateLocation() async {
    final previousLocation = _currentLocation.value;
    final fetchedLocation = await _locationService.fetchLocation();
    final newLocation = fetchedLocation == null
        ? null
        : await _elevationService.addMissingElevation(fetchedLocation);
    
    if (!mounted) return false;
    if (newLocation == null) {
      final message = switch (_locationService.status) {
        LocationStatus.noService => context.l10n.setupFormLocationDisabled,
        LocationStatus.noPermission => context.l10n.setupFormLocationNoPermission,
        LocationStatus.permissionDeniedForever => context.l10n.setupFormLocationDeniedForever,
        LocationStatus.timeout => context.l10n.setupFormLocationTimeout,
        _ => context.l10n.setupFormLocationError,
      };
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(context, message, duration: const Duration(seconds: 2)),
      );
      return false;
    }

    if (!mounted) return false;
    _currentLocation.value = newLocation;
    _changeListener();
    return ContextPosition.hasValidCoordinateChange(previousLocation, newLocation);
  }

  Future<void> updateAddress() async {
    if (_currentLocation.value == null) {
      ScaffoldMessenger.of(context).showAppSnackBar(AppSnackBar.error(context, context.l10n.setupFormAddressNeedsLocation));
      
      return;
    }

    final newAddress = await _addressService.fetchAddress(
      lat: _currentLocation.value!.latitude!,
      lon: _currentLocation.value!.longitude!,
    );

    if (!mounted) return;
    if (newAddress == null) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(context, context.l10n.setupFormAddressError, duration: const Duration(seconds: 2)),
      );
      return;
    }

    if (!mounted) return;
    _currentPlace.value = newAddress;
    _changeListener();
  }

  Future<void> _initAttachmentsDir() async {
    final path = await AttachmentStorageService().getAttachmentsPath();
    if (!mounted) return;
    setState(() => _attachmentsDirPath = path);
  }

  void _onAttachmentsAdded(List<Attachment> newAttachments) {
    _importedAttachments.addAll(newAttachments);
    setState(() => _attachments.addAll(newAttachments));
    _changeListener();
  }

  Future<void> _addAttachments() async {
    final List<Attachment> attachments;
    try {
      attachments = await AttachmentActions.pickAttachments(
        context,
        onImportStarted: () => setState(() => _importingAttachments = true),
      );
    } finally {
      if (mounted) setState(() => _importingAttachments = false);
    }
    if (attachments.isEmpty || !mounted) return;
    _onAttachmentsAdded(attachments);
  }

  void _onAttachmentRemoved(int index) {
    setState(() => _attachments.removeAt(index));
    _changeListener();
  }

  void _onAttachmentRenamed(int index, String name) {
    setState(() => _attachments[index] = _attachments[index].copyWith(name: name));
    _changeListener();
  }

  void _onAttachmentReorder(int oldIndex, int newIndex) {
    setState(() {
      final item = _attachments.removeAt(oldIndex);
      _attachments.insert(newIndex, item);
    });
    _changeListener();
  }

  void _changeListener() {
    final hasChanges = _nameController.text.trim() != (widget.setup?.name ?? '') ||
        _notesController.text.trim() != (widget.setup?.notes ?? '') || 
        _initialDateTimeUtc != _selectedDateTimeUtc || 
        _initialDateTimeLocal != _selectedDateTimeLocal ||

        !ContextPosition.equal(_currentLocation.value, widget.setup?.position) ||
        !ContextPlace.equal(_currentPlace.value, widget.setup?.place) ||
        _currentWeather.value != widget.setup?.weather || 
        !setEquals(_tags, _initialTags) ||
        !setEquals(_setNowIds, _initialSetNowIds) ||
        _isBookmarked != _initialIsBookmarked ||
        
        _bike != _initialBike || 
        _person != _initialPerson ||

        !mapEquals(_bikeAdjustmentValues, _initialBikeAdjustmentValues) ||
        !mapEquals(_personAdjustmentValues, _initialPersonAdjustmentValues) ||
        !listEquals(_attachments, _initialAttachments);

    if (_formHasChanges != hasChanges) {
      setState(() {
        _formHasChanges = hasChanges;
      });
    }
  }

  void _onTabIndexChanged() {
    if (_tabIndex == _tabController.index) return;
    setState(() => _tabIndex = _tabController.index);
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabIndexChanged);
    _tabController.dispose();
    _nameController.removeListener(_changeListener);
    _nameController.dispose();
    _notesController.removeListener(_changeListener);
    _notesController.dispose();
    _currentLocation.dispose();
    _currentPlace.dispose();
    _currentWeather.dispose();
    _adjustmentValuesRevision.dispose();
    // Files imported here but not saved with the setup would be left unlinked.
    unawaited(AttachmentActions.deleteUnsaved(_importedAttachments, saved: _savedAttachments));
    super.dispose();
  }

  Future<void> _resetValuesIfPreviousSetupChanged({
    required Map<String, AdjustmentValue> previousBikeAdjustmentValues,
    required Map<String, AdjustmentValue> previousPersonAdjustmentValues,
  }) async {
    if (mapEquals(_previousBikeAdjustmentValues, previousBikeAdjustmentValues) &&
        mapEquals(_previousPersonAdjustmentValues, previousPersonAdjustmentValues)) {
      return;
    }

    final result = await showConfirmationDialog(
      context,
      title: context.l10n.setupFormResetTitle,
      content: context.l10n.setupFormResetBody,
      trueText: context.l10n.yes,
      falseText: context.l10n.no,
    );
    if (!result || !mounted) return;

    setState(() {
      _setAdjustmentValuesFromPreviousAndInitialAdjustmentValues();
      // An undo would bring back a value from before the reset.
      _guideUndo.clear();
      _bikeValuesRevision++;
      _personValuesRevision++;
    });
    _changeListener();
  }

  Future<void> _pickDate() async {
    final tmpPreviousBikeAdjustmentValues = Map<String, AdjustmentValue>.from(_previousBikeAdjustmentValues);
    final tmpPreviousPersonAdjustmentValues = Map<String, AdjustmentValue>.from(_previousPersonAdjustmentValues);

    final pickedDate = await showDatePicker(
      context: context,
      helpText: context.l10n.setupFormPickDate,
      errorInvalidText: context.l10n.setupFormDateInFuture,
      selectableDayPredicate: (DateTime pickedDate) => !_selectedDateTimeLocal.copyWith(
        day: pickedDate.day,
        month: pickedDate.month,
        year: pickedDate.year,
      ).isAfter(DateTime.now()),
      initialDate: _selectedDateTimeLocal,
      firstDate: _runWindow?.after.toLocal() ?? DateTime(2000),
      lastDate: switch (_runWindow?.before?.toLocal()) {
        final before? when before.isBefore(DateTime.now()) => before,
        _ => DateTime.now(),
      },
    );
    if (!mounted || pickedDate == null) return;

    final DateTime newDateTimeLocal = _selectedDateTimeLocal.copyWith(
      day: pickedDate.day,
      month: pickedDate.month,
      year: pickedDate.year,
    );
    if (newDateTimeLocal == _selectedDateTimeLocal) return;
    if (_isOutsideRunWindow(newDateTimeLocal.toUtc())) {
      _showRunOrderError();
      return;
    }

    setState(() {
      _selectedDateTimeLocal = newDateTimeLocal;
      _selectedDateTimeUtc = newDateTimeLocal.toUtc();
      _setPreviousAdjustmentValues();
      _setInitialAdjustmentValues();
      _setDanglingAdjustmentValues();
    });
    _changeListener();
    unawaited(_loadSetupGuides());
    unawaited(askAndUpdateWeather());

    await _resetValuesIfPreviousSetupChanged(
      previousBikeAdjustmentValues: tmpPreviousBikeAdjustmentValues,
      previousPersonAdjustmentValues: tmpPreviousPersonAdjustmentValues,
    );
  }
    
  Future<void> _pickTime() async {
    final tmpPreviousBikeAdjustmentValues = Map<String, AdjustmentValue>.from(_previousBikeAdjustmentValues);
    final tmpPreviousPersonAdjustmentValues = Map<String, AdjustmentValue>.from(_previousPersonAdjustmentValues);

    final TimeOfDay? pickedTime = await showTimePicker(
      context: context,
      helpText: context.l10n.setupFormPickTime,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTimeLocal),
    );

    if (!mounted || pickedTime == null) return;

    final DateTime newDateTimeLocal = _selectedDateTimeLocal.copyWith(hour: pickedTime.hour, minute: pickedTime.minute);
    if (newDateTimeLocal == _selectedDateTimeLocal) return;
    if (newDateTimeLocal.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showAppSnackBar(AppSnackBar.error(context, context.l10n.setupFormDateTimeInFuture));
      return;
    }
    if (_isOutsideRunWindow(newDateTimeLocal.toUtc())) {
      _showRunOrderError();
      return;
    }

    setState(() {
      _selectedDateTimeLocal = newDateTimeLocal;
      _selectedDateTimeUtc = newDateTimeLocal.toUtc();
      _setPreviousAdjustmentValues();
      _setInitialAdjustmentValues();
      _setDanglingAdjustmentValues();
    });
    _changeListener();
    unawaited(_loadSetupGuides());
    unawaited(askAndUpdateWeather());

    await _resetValuesIfPreviousSetupChanged(
      previousBikeAdjustmentValues: tmpPreviousBikeAdjustmentValues,
      previousPersonAdjustmentValues: tmpPreviousPersonAdjustmentValues,
    );
  }

  Future<void> askAndUpdateWeather() async {
    if (_currentLocation.value == null) return;
    if (_currentWeather.value != null) {
      final result = await showConfirmationDialog(
        context,
        title: context.l10n.updateWeatherTitle,
        content: context.l10n.updateWeatherBody,
        trueText: context.l10n.yes,
        falseText: context.l10n.no,
      );
      if (!result) return;
    }
    await updateWeather();
  }

  Future<void> updateWeather() async {
    if (_currentLocation.value == null) {
      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(context, context.l10n.setupFormWeatherNeedsLocation, duration: const Duration(seconds: 2)),
      );
      return;
    }

    final currentWeather = await _weatherService.fetchWeather(
      lat: _currentLocation.value!.latitude!,
      lon: _currentLocation.value!.longitude!,
      datetime: _selectedDateTimeLocal,
    );

    if (!mounted) return;
    if (currentWeather == null) {

      ScaffoldMessenger.of(context).showAppSnackBar(
        AppSnackBar.error(context, context.l10n.setupFormWeatherError, duration: const Duration(seconds: 2)),
      );
      return;
    }
    
    if (!mounted) return;
    _currentWeather.value = currentWeather;
    _changeListener();
  }

  /// First [FormField] below [root] that is currently showing a validation
  /// error, in build order (which mirrors visual order here).
  BuildContext? _firstInvalidField(BuildContext root) {
    BuildContext? found;
    void visit(Element element) {
      if (found != null) return;
      final state = element is StatefulElement ? element.state : null;
      if (state is FormFieldState && state.hasError) {
        found = element;
        return;
      }
      element.visitChildren(visit);
    }

    root.visitChildElements(visit);
    return found;
  }

  /// Tab owning [fieldContext], or the current tab for fields above the tabs.
  int _tabIndexOf(BuildContext fieldContext) {
    int index = _tabIndex;
    fieldContext.visitAncestorElements((element) {
      if (element.widget.key == _bikeTabKey) {
        index = 0;
        return false;
      }
      if (element.widget.key == _personTabKey) {
        index = 1;
        return false;
      }
      return true;
    });
    return index;
  }

  void _revealFirstInvalidField() {
    final formContext = _formKey.currentContext;
    if (formContext == null) return;
    final invalidField = _firstInvalidField(formContext);
    if (invalidField == null) return;

    const duration = Duration(milliseconds: 250);
    final targetTab = _tabIndexOf(invalidField);
    if (targetTab == _tabIndex) {
      unawaited(Scrollable.ensureVisible(invalidField, alignment: 0.3, duration: duration));
      return;
    }

    _tabController.animateTo(targetTab);
    // The inactive tab is offstage and therefore unpositioned, so it can only
    // be scrolled to once the switched-in tab has been laid out and the tab
    // switch has finished resizing the section (see [AnimatedSize] below) —
    // scrolling into a still-shrinking extent lands short.
    unawaited(Future.delayed(kTabScrollDuration, () {
      if (!mounted || !invalidField.mounted) return;
      unawaited(Scrollable.ensureVisible(invalidField, alignment: 0.3, duration: duration));
    }));
  }

  Set<String> _savedSetNowIds() {
    final provenance = _pressureDriftProvenance;
    if (provenance != null) {
      return PressureDriftService.keptSetNowIds(
        ids: _setNowIds,
        values: _bikeAdjustmentValues,
        provenance: provenance,
        currentWeather: _currentWeather.value,
        currentPosition: _currentLocation.value,
      );
    }
    // Without the pressure assistant an edit leaves the saved marks as they are.
    return widget.mode == SetupPageMode.edit ? widget.setup?.setNowAdjustmentIds ?? const {} : const {};
  }

  void _saveSetup() {
    if (!_formKey.currentState!.validate()) {
      unawaited(HapticFeedback.errorNotification());
      _revealFirstInvalidField();
      return;
    }
    if (_isOutsideRunWindow(_selectedDateTimeUtc)) {
      _showRunOrderError();
      return;
    }
    final nameText = _nameController.text.trim();
    final name = nameText.isEmpty ? null : nameText;
    final notesText = _notesController.text.trim();
    final notes = notesText.isEmpty ? null : notesText;

    _formHasChanges = false;
    if (!mounted) return;
    _savedAttachments = _attachments;
    Navigator.pop(
      context,
      Setup(
        id: widget.mode == SetupPageMode.edit ? widget.setup?.id : null,
        isDeleted: widget.setup?.isDeleted,
        lastModified: DateTime.now(),
        name: name,
        datetime: _selectedDateTimeUtc,
        datetimeLocal: _selectedDateTimeLocal,
        notes: notes,
        tags: _tags,
        isBookmarked: _isBookmarked,
        bike: _bike,
        person: _person,
        bikeAdjustmentValues: Map.of(_bikeAdjustmentValues),
        personAdjustmentValues: Map.of(_personAdjustmentValues),
        position: _currentLocation.value,
        place: _currentPlace.value,
        weather: _currentWeather.value,
        setNowAdjustmentIds: _savedSetNowIds(),
        attachments: _attachments,
        testSessionId: widget.mode == SetupPageMode.edit || widget.mode == SetupPageMode.nextRun
            ? widget.setup?.testSessionId
            : null,
        sourceSetupId: widget.setup?.sourceSetupId,
        sourceKind: widget.setup?.sourceKind,
      ),
    );
  }

  void _onBikeAdjustmentValueChanged({required Adjustment adjustment, required AdjustmentValue newValue}) {
    _bikeAdjustmentValues[adjustment.id] = newValue;
    _dropStaleSetNowId(adjustment.id);
    _dropStaleGuideUndo(adjustment.id);
    _adjustmentValuesRevision.value++;
    _changeListener();
  }

  /// A changed pressure is a reference on its own, so its mark goes.
  void _dropStaleSetNowId(String adjustmentId) {
    final reference = _pressureDriftProvenance?[adjustmentId];
    if (reference == null) return;
    if (_bikeAdjustmentValues[adjustmentId] != reference.value) _setNowIds.remove(adjustmentId);
  }

  /// Once the value is no longer the applied one, undoing it would overwrite
  /// the rider's own value.
  void _dropStaleGuideUndo(String adjustmentId) {
    if (_guideUndo[adjustmentId]?.applied != _bikeAdjustmentValues[adjustmentId]) _guideUndo.remove(adjustmentId);
  }

  void _onPersonAdjustmentValueChanged({required Adjustment adjustment, required AdjustmentValue newValue}) {
    _personAdjustmentValues[adjustment.id] = newValue;
    _adjustmentValuesRevision.value++;
    _changeListener();
  }

  void _removeFromBikeAdjustmentValues({required Adjustment adjustment}) {
    _bikeAdjustmentValues.remove(adjustment.id);
    _dropStaleSetNowId(adjustment.id);
    _dropStaleGuideUndo(adjustment.id);
    _adjustmentValuesRevision.value++;
    _changeListener();
  }

  void _removeFromPersonAdjustmentValues({required Adjustment adjustment}) {
    _personAdjustmentValues.remove(adjustment.id);
    _adjustmentValuesRevision.value++;
    _changeListener();
  }

  Future<void> _onAddBikeCategoricalOption({required CategoricalAdjustment adjustment, required String option}) async {
    final appRepository = context.read<AppRepository>();
    final component = appRepository.components.values.firstWhereOrNull((c) => c.adjustments.any((a) => a.id == adjustment.id));
    if (component == null) return;
    final updated = component.adjustments
        .map((a) => a.id == adjustment.id && a is CategoricalAdjustment ? a.copyWith(options: {...a.options, option}) : a)
        .toList();
    await appRepository.editComponents([component.copyWith(adjustments: updated)]);
  }

  Future<void> _onAddPersonCategoricalOption({required CategoricalAdjustment adjustment, required String option}) async {
    final appRepository = context.read<AppRepository>();
    final person = appRepository.persons.values.firstWhereOrNull((p) => p.adjustments.any((a) => a.id == adjustment.id));
    if (person == null) return;
    final updated = person.adjustments
        .map((a) => a.id == adjustment.id && a is CategoricalAdjustment ? a.copyWith(options: {...a.options, option}) : a)
        .toList();
    await appRepository.editPerson(person.copyWith(adjustments: updated));
  }

  void _handlePopInvoked(bool didPop, dynamic result) async {
    if (didPop) return;
    // Run 1 starts as an unchanged copy, but leaving it drops the whole session.
    final shouldDiscard = _isFirstRun
        ? await showConfirmationDialog(
            context,
            title: context.l10n.testSessionDiscardTitle,
            content: context.l10n.testSessionDiscardBody,
            trueText: context.l10n.testSessionDiscardConfirm,
            falseText: context.l10n.cancel,
            isDestructive: true,
          )
        : _formHasChanges && await showDiscardChangesDialog(context);
    if (!mounted) return;
    if (!shouldDiscard) return;
    Navigator.of(context).pop(null);
  }

  TextFormField _nameTextFormField() {
    return TextFormField(
      controller: _nameController,
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: (text) {
        setState(() {});
      },
      decoration: InputDecoration(
        labelText: context.l10n.setupFormNameLabel,
        border: const OutlineInputBorder(),
        hintText: context.l10n.setupFormNameHint,
        fillColor: Theme.of(context).extension<ValueHighlightColors>()!.changedFill,
        filled: widget.mode == SetupPageMode.edit && _nameController.text.trim() != (widget.setup?.name ?? ''),
      ),
    );
  }

  TextFormField _notesTextFormField() {
    return TextFormField(
      controller: _notesController,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      minLines: 2,
      onChanged: (text) {
        setState(() {});
      },
      maxLines: null,
      decoration: InputDecoration(
        labelText: context.l10n.notesOptionalLabel,
        border: const OutlineInputBorder(),
        hintText: context.l10n.setupFormNotesHint,
        fillColor: Theme.of(context).extension<ValueHighlightColors>()!.changedFill,
        filled: widget.mode == SetupPageMode.edit && (_notesController.text.trim() != (widget.setup?.notes ?? '')),
      ),
    );
  }

  Widget _wrap() {
    final appSettings = context.read<AppSettings>();
    return ListenableBuilder(
      listenable: Listenable.merge([
        _locationService, 
        _addressService, 
        _weatherService, 
        _currentLocation,
        _currentPlace,
        _currentWeather]),
      builder: (context, child) { 
        return Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ActionChip(
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: const Icon(Icons.calendar_month),
              label: Text(
                DateFormat(appSettings.dateFormat, context.l10n.localeName).format(_selectedDateTimeLocal),
              ),
              backgroundColor: widget.mode == SetupPageMode.edit && (_selectedDateTimeUtc.year != _initialDateTimeUtc.year || _selectedDateTimeUtc.month != _initialDateTimeUtc.month || _selectedDateTimeUtc.day != _initialDateTimeUtc.day)
                  ? Theme.of(context).extension<ValueHighlightColors>()!.changedFill
                  : null,
              onPressed: _pickDate,
            ),
            ActionChip(
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: const Icon(Icons.access_time),
              label: Text(
                DateFormat(appSettings.timeFormat, context.l10n.localeName).format(_selectedDateTimeLocal),
              ),
              backgroundColor: widget.mode == SetupPageMode.edit && (_selectedDateTimeUtc.hour != _initialDateTimeUtc.hour || _selectedDateTimeUtc.minute != _initialDateTimeUtc.minute)
                  ? Theme.of(context).extension<ValueHighlightColors>()!.changedFill
                  : null,
              onPressed: _pickTime,
            ),
            ActionChip(
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: widget.mode == SetupPageMode.edit && (!ContextPosition.equal(_currentLocation.value, widget.setup?.position) || !ContextPlace.equal(_currentPlace.value, widget.setup?.place))
                  ? Theme.of(context).extension<ValueHighlightColors>()!.changedFill
                  : null,
              onPressed: _locationService.status == LocationStatus.searching || _addressService.status == AddressStatus.searching
                  ? null
                  : () async {
                      final result = await showSetLocationPlaceSheet(context: context, locationService: _locationService, currentLocation: _currentLocation.value, addressService: _addressService, currentPlace: _currentPlace.value);
                      if (result == null) return;

                      final requestWeatherUpdate = ContextPosition.hasValidCoordinateChange(
                        _currentLocation.value,
                        result.location,
                      );

                      if (result.location != null) {
                        _locationService.setStatus(LocationStatus.success);
                        _currentLocation.value = result.location;
                      }

                      if (result.place != null) {
                        _addressService.setStatus(AddressStatus.success);
                        _currentPlace.value = result.place;
                      }

                      if (requestWeatherUpdate) { // After setting new location: _currentLocation = result.location
                        unawaited(askAndUpdateWeather());
                      }

                      _changeListener();
                    },
              avatar: switch (_locationService.status) {
                LocationStatus.idle || LocationStatus.success => switch (_addressService.status) {
                  AddressStatus.idle || 
                  AddressStatus.searching || 
                  AddressStatus.success => _currentLocation.value == null ? const Icon(Icons.location_searching) : const Icon(Icons.my_location),
                  AddressStatus.error => Icon(Icons.error, color: Theme.of(context).colorScheme.error),
                },
                LocationStatus.searching => switch (_addressService.status) {
                  _ => const Icon(Icons.location_searching),
                },
                LocationStatus.noPermission || LocationStatus.permissionDeniedForever || LocationStatus.noService || LocationStatus.timeout || LocationStatus.error => switch (_addressService.status) {
                  _ => Icon(Icons.location_disabled, color: Theme.of(context).colorScheme.error)
                },
              },
              label: switch (_locationService.status) {
                LocationStatus.idle || LocationStatus.success => switch (_addressService.status) {
                  AddressStatus.searching => const ChipLoadingIndicator(),
                  AddressStatus.idle || AddressStatus.success => _currentPlace.value != null
                      ? Text("${_currentPlace.value?.locality}, ${_currentPlace.value?.isoCountryCode}") 
                      : const Text("-"),
                  AddressStatus.error => _currentPlace.value != null
                      ? Text("${_currentPlace.value?.locality}, ${_currentPlace.value?.isoCountryCode}") 
                      : Text(context.l10n.setupFormChipAddressError),
                },
                LocationStatus.searching => switch (_addressService.status) {
                  _ => const ChipLoadingIndicator(),
                },
                LocationStatus.noService => switch (_addressService.status) {
                  AddressStatus.searching => const ChipLoadingIndicator(),
                  AddressStatus.idle || AddressStatus.success || AddressStatus.error => _currentPlace.value != null
                      ? Text("${_currentPlace.value?.locality}, ${_currentPlace.value?.isoCountryCode}") 
                      : Text(context.l10n.setupFormChipNoGpsService),
                },
                LocationStatus.noPermission || LocationStatus.permissionDeniedForever => switch (_addressService.status) {
                  AddressStatus.searching => const ChipLoadingIndicator(),
                  AddressStatus.idle || AddressStatus.success || AddressStatus.error => _currentPlace.value != null
                      ? Text("${_currentPlace.value?.locality}, ${_currentPlace.value?.isoCountryCode}") 
                      : Text(context.l10n.setupFormChipNoGpsPermission),
                },
                LocationStatus.timeout => switch (_addressService.status) {
                  AddressStatus.searching => const ChipLoadingIndicator(),
                  AddressStatus.idle || AddressStatus.success || AddressStatus.error => _currentPlace.value != null
                      ? Text("${_currentPlace.value?.locality}, ${_currentPlace.value?.isoCountryCode}")
                      : Text(context.l10n.setupFormChipGpsTimeout),
                },
                LocationStatus.error => switch (_addressService.status) {
                  AddressStatus.searching => const ChipLoadingIndicator(),
                  AddressStatus.idle || AddressStatus.success || AddressStatus.error => _currentPlace.value != null
                      ? Text("${_currentPlace.value?.locality}, ${_currentPlace.value?.isoCountryCode}") 
                      : Text(context.l10n.setupFormChipLocationError),
                },
              }
            ),
            ActionChip(
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: switch (_weatherService.status) {
                WeatherIdle() => Icon(_currentWeather.value?.getIconData() ?? Icons.cloudy_snowing),
                WeatherSearching() => const Icon(Icons.cloudy_snowing),
                WeatherSuccess() => Icon(_currentWeather.value?.getIconData() ?? Icons.cloudy_snowing),
                WeatherError() => Icon(Icons.error, color: Theme.of(context).colorScheme.error),
              },
              label: switch (_weatherService.status) {
                WeatherIdle() => Text(_currentWeather.value?.getWeatherCodeLabel(context.l10n) ?? "-"),
                WeatherSearching() => const ChipLoadingIndicator(),
                WeatherSuccess() => Text(_currentWeather.value?.getWeatherCodeLabel(context.l10n) ?? "-"),
                WeatherError() => Text(context.l10n.setupFormChipWeatherError),
              },
              backgroundColor: widget.mode == SetupPageMode.edit && _currentWeather.value?.withoutCondition() != widget.setup?.weather?.withoutCondition()
                  ? Theme.of(context).extension<ValueHighlightColors>()!.changedFill
                  : null,
              onPressed: _locationService.status == LocationStatus.searching || _weatherService.status is WeatherSearching
                  ? null
                  : () async {
                      final ContextWeather? newWeather = await showSetWeatherSheet(
                        context: context,
                        currentWeather: _currentWeather.value,
                        weatherService: _weatherService,
                        locationService: _locationService,
                        currentLocation: _currentLocation.value,
                        selectedDateTime: _selectedDateTimeLocal,
                      );
                      if (newWeather == null) return;
                      _weatherService.setStatus(const WeatherSuccess());
                      _currentWeather.value = newWeather;
                      _changeListener();
                    },
            ),
            Semantics(
              container: true,
              identifier: AutomationIds.setupFormCondition,
              child: ActionChip(
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: Icon(_currentWeather.value?.condition?.iconData ?? Icons.edit_road, color: _currentWeather.value?.condition?.color),
              label: _weatherService.status is WeatherSearching
                ? const ChipLoadingIndicator()
                : Text(_currentWeather.value?.condition?.label(context.l10n) ?? "-"),
              backgroundColor: widget.mode == SetupPageMode.edit && _currentWeather.value?.condition != widget.setup?.weather?.condition
                  ? Theme.of(context).extension<ValueHighlightColors>()!.changedFill
                  : null,
              onPressed: _locationService.status == LocationStatus.searching || _weatherService.status is WeatherSearching
                  ? null
                  : () => showSetConditionSheet(
                      context: context,
                      currentCondition: _currentWeather.value?.condition,
                      onSelected: (Condition newValue) {
                        setState(() {
                          _currentWeather.value ??= ContextWeather(currentDateTime: _selectedDateTimeLocal);
                          _currentWeather.value = _currentWeather.value?.copyWith(
                            condition: newValue,
                            conditionManuallySet: true,
                          );
                        });
                        _changeListener();
                      },
              ),
              ),
            ),
            if (appSettings.enableSetupBookmark)
              FilterChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: const SizedBox.shrink(),
                labelPadding: const EdgeInsets.symmetric(vertical: 2),
                padding: EdgeInsets.zero,
                avatar: Icon(_isBookmarked ? Icons.bookmark : Icons.bookmark_border),
                tooltip: _isBookmarked ? context.l10n.setupTooltipRemoveBookmark : context.l10n.setupTooltipBookmark,
                showCheckmark: false,
                selected: _isBookmarked,
                backgroundColor: widget.mode == SetupPageMode.edit && _isBookmarked != _initialIsBookmarked
                    ? Theme.of(context).extension<ValueHighlightColors>()!.changedFill
                    : null,
                onSelected: (bool selected) {
                  setState(() => _isBookmarked = selected);
                  _changeListener();
                },
              ),
            if (appSettings.enableSetupTags) ... [
              ..._tags.map((tag) => FilterChip(
                avatar: const Icon(Icons.tag),
                  showCheckmark: false,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selected: widget.mode != SetupPageMode.edit,
                  label: Text(tag), 
                  onSelected: (_) {
                    setState(() => _tags.remove(tag));
                    _changeListener();
                  },
                  onDeleted: () {
                    setState(() => _tags.remove(tag));
                    _changeListener();
                  },
                  backgroundColor: widget.mode == SetupPageMode.edit && !widget.setup!.tags.contains(tag)
                      ? Theme.of(context).extension<ValueHighlightColors>()!.changedFill
                      : null,
                ),
              ),
              Semantics(
                container: true,
                identifier: AutomationIds.setupFormAddTags,
                child: ActionChip(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: const SizedBox.shrink(),
                  labelPadding: const EdgeInsets.symmetric(vertical: 2),
                  padding: EdgeInsets.zero,
                  avatar: const Icon(Icons.tag),
                  tooltip: context.l10n.setupFormAddTags,
                  onPressed: () async {
                    await showSetTagsSheet(
                      context: context,
                      tags: _tags,
                      availableTags: context.read<AppRepository>().setupTags,
                      title: context.l10n.setupFormAddTags,
                      subtitle: context.l10n.setupTagsSubtitle,
                      onChanged: (Set<String> newTags) {
                        setState(() => _tags = newTags);
                        _changeListener();
                      },
                    );
                  },
                ),
              ),
            ],
            if (_attachmentsDirPath != null)
              ActionChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: const SizedBox.shrink(),
                labelPadding: const EdgeInsets.symmetric(vertical: 2),
                padding: EdgeInsets.zero,
                avatar: const Icon(Icons.attach_file),
                tooltip: context.l10n.addAttachmentTooltip,
                backgroundColor: widget.mode == SetupPageMode.edit && !listEquals(_attachments, _initialAttachments)
                    ? Theme.of(context).extension<ValueHighlightColors>()!.changedFill
                    : null,
                onPressed: _importingAttachments ? null : _addAttachments,
              ),
          ],
        );
      },
    );
  }

  Widget _bikeField({required Map<String, Bike> bikes}) {
    // A run stays on the bike of its session.
    if (widget.mode == SetupPageMode.nextRun || _runSession != null) {
      final scheme = Theme.of(context).colorScheme;
      // Dimmed like the locked type field of the component form.
      final disabled = Theme.of(context).disabledColor;
      return InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          labelText: context.l10n.setupFormBikeLabel,
          enabled: false,
          border: const OutlineInputBorder(),
          suffixIcon: const Icon(Icons.lock_outline),
        ),
        child: Row(
          spacing: 8,
          children: [
            Icon(Bike.iconData, color: disabled),
            Expanded(
              child: Text(
                bikes[_bike]?.name ?? context.l10n.bikeNotFound,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: bikes.containsKey(_bike) ? disabled : scheme.error),
              ),
            ),
          ],
        ),
      );
    }
    // A setup recorded or changed now would land between the runs of a session,
    // so a bike running one can't be picked, and one preset says so before
    // anything is entered. Runs of the running session never get here: their
    // bike is locked above.
    final appRepository = context.read<AppRepository>();
    bool isRunning(String bikeId) => appRepository.runningSessionFor(bikeId) != null;
    final runningError = widget.mode == SetupPageMode.edit
        ? context.l10n.setupFormSessionRunningEdit
        : context.l10n.setupFormSessionRunningRecord;
    return DropdownButtonFormField<String>(
      initialValue: _bike,
      isExpanded: true,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      forceErrorText: isRunning(_bike) ? runningError : null,
      decoration: InputDecoration(
        labelText: context.l10n.setupFormBikeLabel,
        errorMaxLines: 2,
        border: const OutlineInputBorder(),
        hintText: context.l10n.setupFormBikeHint,
        fillColor: Theme.of(context).extension<ValueHighlightColors>()!.changedFill,
        filled: widget.mode == SetupPageMode.edit && _bike != widget.setup?.bike,
      ),
      validator: (String? newBike) {
        if (newBike == null) return context.l10n.setupFormBikeEmpty;
        if (!bikes.keys.contains(newBike)) return context.l10n.setupFormBikeInvalid;
        return null;
      },
      items: bikes.values.map((b) {
        final running = isRunning(b.id);
        // The preset bike stays selectable, so the field can still show it.
        final enabled = !running || b.id == _bike;
        final row = Row(
          spacing: 8,
          children: [
            const Icon(Bike.iconData),
            Expanded(
              child: Text(b.name, overflow: TextOverflow.ellipsis),
            ),
            if (running) ...[
              const Icon(TestSession.iconData, size: 16),
              Text(context.l10n.setupFormSessionRunning, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        );
        return DropdownMenuItem<String>(
          value: b.id,
          enabled: enabled,
          // A disabled item looks like any other, so it is dimmed like a disabled control.
          child: enabled ? row : Opacity(opacity: 0.38, child: row),
        );
      }).toList() + [
        if (!bikes.containsKey(_bike))
        DropdownMenuItem<String>(
          value: _bike,
          child: Row(
            spacing: 8,
            children: [
              Icon(Bike.iconData, color: Theme.of(context).colorScheme.error),
              Expanded(child: Text(context.l10n.bikeNotFound, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.error)))
            ],
          ),
        ),
      ],
      onChanged: _onBikeChange,
    );
  }

  String _sessionExplanation(TestSession session) {
    final source = context.read<AppRepository>().setups[widget.setup?.sourceSetupId];
    final l10n = context.l10n;
    final from = source == null
        ? l10n.setupFormSessionFromFallback
        : l10n.setupFormSessionFromSetup(source.label(context.l10n));
    // Starting a session lands here unexpectedly, so the first run says what to do.
    return switch ((session.method, _isFirstRun)) {
      (Tournament(), true) => l10n.setupFormSessionFirstTournament(from),
      (Tournament(), false) => l10n.setupFormSessionNextTournament(from),
      (_, true) => l10n.setupFormSessionFirstBase,
      _ => l10n.setupFormSessionNextBase,
    };
  }

  Widget _tabBar() {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: TabBar.secondary(
        controller: _tabController,
        tabs: const <Widget>[
          Tab(icon: Icon(Bike.iconData)),
          Tab(icon: Icon(Person.iconData)),
        ],
      ),
    );
  }

  void _onSetNowChanged(String adjustmentId, bool setNow) {
    setState(() => setNow ? _setNowIds.add(adjustmentId) : _setNowIds.remove(adjustmentId));
    _changeListener();
  }

  Widget? _pressureCheck(List<Component> bikeComponents) {
    final provenance = _pressureDriftProvenance;
    if (provenance == null) return null;
    final appSettings = context.read<AppSettings>();
    final hiddenTypes = appSettings.pressureCheckHiddenComponentTypes;
    final components = bikeComponents.where((component) => !hiddenTypes.contains(component.componentType)).toList();
    if (!PressureDriftService.hasPressureAdjustment(components)) return null;

    return ListenableBuilder(
      listenable: Listenable.merge([
        _currentLocation,
        _currentWeather,
        _locationService,
        _elevationService,
        _weatherService,
        _adjustmentValuesRevision,
      ]),
      builder: (context, child) {
        final check = PressureDriftService.check(
          components: components,
          provenance: provenance,
          currentWeather: _currentWeather.value,
          currentPosition: _currentLocation.value,
          at: _selectedDateTimeUtc,
          significanceThreshold: appSettings.pressureCheckThreshold,
        );
        final gap = check.gap;
        final fetching =
            _locationService.status == LocationStatus.searching ||
            _elevationService.status == ElevationStatus.searching ||
            _weatherService.status is WeatherSearching;
        // A mark only counts while the pressure still reads its reference value.
        final setNowAvailableIds = {
          for (final entry in check.entries)
            if (_bikeAdjustmentValues[entry.adjustmentId] == provenance[entry.adjustmentId]?.value)
              entry.adjustmentId,
        };
        return PressureDriftCard(
          check: check,
          // A fetch only matters while the current conditions are what's missing.
          loading: fetching && (gap == null || gap == PressureDriftGap.noCurrentConditions),
          setNowIds: _setNowIds.intersection(setNowAvailableIds),
          setNowAvailableIds: setNowAvailableIds,
          onSetNowChanged: _onSetNowChanged,
        );
      },
    );
  }

  /// While a run is edited, the locks that held when it was ridden. They stay
  /// editable: a different value records what was really ridden.
  Widget? _runLocksNote(List<Component> bikeComponents) {
    final session = _runSession;
    final run = widget.setup;
    if (widget.mode != SetupPageMode.edit || session == null || run == null) return null;
    final locks = TestSessionService.locksDuring(session, run);
    if (locks.isEmpty) return null;

    final l10n = context.l10n;
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodySmall?.copyWith(color: color);
    final adjustments = {
      for (final component in bikeComponents)
        for (final adjustment in component.adjustments) adjustment.id: adjustment,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          for (final MapEntry(key: id, value: value) in locks.entries)
            Row(
              spacing: 8,
              children: [
                Icon(Icons.lock, size: 16, color: color),
                Expanded(
                  child: Text(
                    l10n.testSessionLockEventLocked(
                      adjustments[id]?.name ?? l10n.testSessionAdjustmentNotFoundCaps,
                      '${value.displayText(l10n)}${adjustments[id]?.unitSuffix() ?? ''}',
                    ),
                    style: style,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          Text(l10n.testSessionRunLockedHint, style: style),
        ],
      ),
    );
  }

  Widget? _setupGuide(List<Component> bikeComponents) {
    final appSettings = context.read<AppSettings>();
    if (!appSettings.enableSetupGuides) return null;
    final catalog = context.read<ComponentCatalogRepository>();
    final guided = guidedComponents(bikeComponents, resolve: (component) => catalog.loadedPreset(component.preset!));
    if (guided.isEmpty) return null;
    final firstSetup = guidedComponentsWithoutValues(
      bikeComponents,
      resolve: (component) => catalog.loadedPreset(component.preset!),
      previousValues: _previousBikeAdjustmentValues,
    ).isNotEmpty;

    return ListenableBuilder(
      listenable: _adjustmentValuesRevision,
      builder: (context, child) {
        final inputs = _guideInputs();
        final sections = [
          for (final component in guided)
            if (component.evaluate(inputs, _bikeAdjustmentValues, context.l10n) case final recommendations
                when recommendations.isNotEmpty)
              SetupGuideSection(component, recommendations),
        ];
        final canApplyAll = sections.any(
          (section) => section.recommendations.any((r) => r.value != null && r.current != r.value),
        );
        return SetupGuideCard(
          sections: sections,
          inputs: inputs,
          weightInput: _guideWeightInput(),
          onApply: _applyGuideValue,
          onApplyAll: canApplyAll ? () => _applyAllGuideValues(sections, inputs) : null,
          undoableIds: _guideUndo.keys.toSet(),
          onUndo: _undoGuideValue,
          onCompleteDetails: (section, axisIds) => unawaited(completeGuideDetails(context, section.guided, axisIds)),
          initiallyExpanded: firstSetup,
        );
      },
    );
  }

  /// Provides every guided component's recommendations to the adjuster
  /// tooltips below, including components that already have values. Always
  /// in the tree, so the bike tab keeps its state when the catalog loads.
  Widget _setupGuideScope(List<Component> bikeComponents, Widget child) {
    final guided = context.read<AppSettings>().enableSetupGuides
        ? guidedComponents(
            bikeComponents,
            resolve: (component) => context.read<ComponentCatalogRepository>().loadedPreset(component.preset!),
          )
        : const <GuidedComponent>[];

    return ListenableBuilder(
      listenable: _adjustmentValuesRevision,
      builder: (context, child) {
        final inputs = _guideInputs();
        return SetupGuideScope(
          sections: [
            for (final component in guided)
              SetupGuideSection(component, component.evaluate(inputs, _bikeAdjustmentValues, context.l10n)),
          ],
          child: child!,
        );
      },
      child: child,
    );
  }

  GuideInputs _guideInputs() => guideInputsFor(
    context.read<AppRepository>().persons[_person],
    values: _personAdjustmentValues,
    previousValues: _previousPersonAdjustmentValues,
    fallbackWeight: _guideFallbackWeight,
  );

  /// The card's weight field while the rider has no recorded riding weight. It
  /// writes the rider's attribute where there is one, else a weight that only
  /// lives on this page.
  GuideWeightInput? _guideWeightInput() {
    final person = context.read<AppSettings>().enablePerson ? context.read<AppRepository>().persons[_person] : null;
    final weightAdjustment = person?.adjustments.firstWhereOrNull((a) => adjustmentRole(a) == 'riding_weight');
    if (weightAdjustment != null && _previousPersonAdjustmentValues.containsKey(weightAdjustment.id)) return null;

    if ((person, weightAdjustment) case (final rider?, NumericalAdjustment(unit: final KnownUnit unit) && final attribute)
        when unit.quantity == UnitQuantity.mass) {
      return GuideWeightInput(
        weight: _personAdjustmentValues[attribute.id]?.asNum?.toDouble(),
        unit: unit,
        hint: context.l10n.setupFormGuideWeightSaved(rider.name),
        onChanged: (weight) {
          setState(() => _personValuesRevision++);
          if (weight == null) {
            _removeFromPersonAdjustmentValues(adjustment: attribute);
          } else {
            _onPersonAdjustmentValueChanged(adjustment: attribute, newValue: NumericalValue(weight));
          }
        },
      );
    }
    return GuideWeightInput(
      weight: _guideFallbackWeight,
      unit: const GuideInputs().riderWeightUnit,
      hint: context.l10n.setupFormGuideWeightLocal,
      onChanged: (weight) {
        _guideFallbackWeight = weight;
        _adjustmentValuesRevision.value++;
      },
      onAddToRider: person != null && weightAdjustment == null ? () => unawaited(_addRidingWeightTo(person)) : null,
      addToRiderLabel: person == null ? null : context.l10n.setupFormGuideAddWeight(person.name),
    );
  }

  /// Gives [person] a riding-weight attribute and moves the card's weight into
  /// this setup's value of it.
  Future<void> _addRidingWeightTo(Person person) async {
    unawaited(HapticFeedback.selectionClick());
    final adjustment = ridingWeightPresetFor(context.l10n).deepCopy();
    await context.read<AppRepository>().editPerson(
      person.copyWith(adjustments: [...person.adjustments, adjustment]),
    );
    if (!mounted) return;
    final weight = _guideFallbackWeight;
    _guideFallbackWeight = null;
    setState(() => _personValuesRevision++);
    if (weight == null) {
      _adjustmentValuesRevision.value++;
    } else {
      _onPersonAdjustmentValueChanged(adjustment: adjustment, newValue: NumericalValue(weight));
    }
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.success(context, context.l10n.setupFormGuideWeightAdded(person.name)),
    );
  }

  void _applyGuideValue(GuideRecommendation recommendation) {
    final adjustment = recommendation.adjustment;
    final value = recommendation.value!;
    final l10n = context.l10n;
    final previous = {adjustment: _bikeAdjustmentValues[adjustment.id]};
    unawaited(HapticFeedback.selectionClick());
    _setBikeAdjustmentValues({adjustment: value});
    _guideUndo[adjustment.id] = (applied: value, previous: previous[adjustment]);
    _showGuideAppliedSnackBar(
      l10n.setupFormGuideAppliedOne(adjustment.name, guideValueText(adjustment, value, l10n)),
      onUndo: () => _setBikeAdjustmentValues(previous),
    );
  }

  /// Tapping an applied row again. It shows no snackbar of its own, and the
  /// applied one goes: its undo has just been done.
  void _undoGuideValue(GuideRecommendation recommendation) {
    final adjustment = recommendation.adjustment;
    final undo = _guideUndo[adjustment.id];
    if (undo == null) return;
    unawaited(HapticFeedback.selectionClick());
    _setBikeAdjustmentValues({adjustment: undo.previous});
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  void _applyAllGuideValues(List<SetupGuideSection> sections, GuideInputs inputs) {
    final values = {
      for (final section in sections) ...guideValuesToApply(section.guided, inputs, _bikeAdjustmentValues, context.l10n),
    };
    if (values.isEmpty) return;
    unawaited(HapticFeedback.mediumImpact());
    final previous = {for (final adjustment in values.keys) adjustment: _bikeAdjustmentValues[adjustment.id]};
    final previousNotes = _notesController.text;
    _setBikeAdjustmentValues(values);
    for (final MapEntry(key: adjustment, value: value) in values.entries) {
      _guideUndo[adjustment.id] = (applied: value, previous: previous[adjustment]);
    }
    final guides = sections.map((section) => section.guided.guide).toList();
    _notesController.text = appendNotesLine(
      previousNotes,
      guideNotesLine(guides, inputs, context.l10n),
      // Apply all after a language switch must not add a second line.
      equivalents: [
        for (final locale in AppLocalizations.supportedLocales)
          for (final sourceLabels in const [false, true])
            guideNotesLine(guides, inputs, lookupAppLocalizations(locale), sourceLabels: sourceLabels),
      ],
    );
    final appliedNotes = _notesController.text;
    _showGuideAppliedSnackBar(
      context.l10n.setupFormGuideApplied(values.length),
      onUndo: () {
        _setBikeAdjustmentValues(previous);
        // Notes the rider has edited since stay as they are.
        if (_notesController.text == appliedNotes) _notesController.text = previousNotes;
      },
    );
  }

  /// Sets or, for a null value, clears the values and makes the bike tab's
  /// fields read them again.
  void _setBikeAdjustmentValues(Map<Adjustment, AdjustmentValue?> values) {
    setState(() => _bikeValuesRevision++);
    for (final MapEntry(key: adjustment, value: value) in values.entries) {
      if (value == null) {
        _removeFromBikeAdjustmentValues(adjustment: adjustment);
      } else {
        _onBikeAdjustmentValueChanged(adjustment: adjustment, newValue: value);
      }
    }
  }

  /// Replaces any earlier one, so tapping several rows leaves only the latest
  /// undo instead of a queue.
  void _showGuideAppliedSnackBar(String message, {required VoidCallback onUndo}) {
    ScaffoldMessenger.of(context).showAppSnackBar(
      AppSnackBar.success(
        context,
        message,
        action: AppSnackBarAction(
          label: context.l10n.undo,
          onPressed: () {
            if (mounted) onUndo();
          },
        ),
      ),
    );
  }

  Widget _bikeTab(AppRepository appRepository, List<Component> bikeComponents) {
    final inSession = _runSession != null;
    final visible = _visibleIds;
    final shownComponents = visible == null
        ? bikeComponents
        : [
            for (final component in bikeComponents)
              if (component.adjustments.any((a) => visible.contains(a.id))) _onlyVisible(component, visible),
          ];
    final headers = inSession
        ? [?_runLocksNote(bikeComponents)]
        : [?_setupGuide(bikeComponents), ?_pressureCheck(bikeComponents)];
    final tab = SetupBikeTab(
      bike: _bike,
      header: headers.length > 1
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: headers)
          : headers.firstOrNull,
      valuesRevision: _bikeValuesRevision,
      bikeComponents: shownComponents,
      readOnlyIds: {
        for (final component in shownComponents)
          for (final adjustment in component.adjustments)
            if (_isReadOnly(adjustment.id)) adjustment.id,
      },
      allComponents: appRepository.components,
      bikes: appRepository.bikes,
      ancestorsOf: (componentId) => appRepository.componentHierarchy.ancestorsBelowBikeAt(componentId, _selectedDateTimeUtc),
      bikeAdjustmentValues: _bikeAdjustmentValues,
      previousBikeAdjustmentValues: _previousBikeAdjustmentValues,
      initialBikeAdjustmentValues: _initialBikeAdjustmentValues,
      danglingBikeAdjustmentValues: _danglingBikeAdjustmentValues,
      onAdjustmentValueChanged: _onBikeAdjustmentValueChanged,
      onRemoveFromAdjustmentValues: _removeFromBikeAdjustmentValues,
      onAddCategoricalOption: _onAddBikeCategoricalOption,
      allowAdding: !inSession,
      onDanglingRemove: (id) {
        setState(() {
          _danglingBikeAdjustmentValues.remove(id);
          _bikeAdjustmentValues.remove(id);
        });
        _changeListener();
      },
    );
    return _setupGuideScope(bikeComponents, tab);
  }

  Widget _personTab(AppRepository appRepository) {
    final visible = _visibleIds;
    final person = appRepository.persons[_person];
    return SetupPersonTab(
      bike: _bike,
      personId: _person,
      persons: visible == null || person == null
          ? appRepository.persons
          : {
              ...appRepository.persons,
              person.id: person.copyWith(
                adjustments: person.adjustments.where((a) => visible.contains(a.id)).toList(),
              ),
            },
      readOnlyIds: {...?person?.adjustments.map((a) => a.id).where(_isReadOnly)},
      personAdjustmentValues: _personAdjustmentValues,
      previousPersonAdjustmentValues: _previousPersonAdjustmentValues,
      valuesRevision: _personValuesRevision,
      initialPersonAdjustmentValues: _initialPersonAdjustmentValues,
      danglingPersonAdjustmentValues: _danglingPersonAdjustmentValues,
      onAdjustmentValueChanged: _onPersonAdjustmentValueChanged,
      onRemoveFromAdjustmentValues: _removeFromPersonAdjustmentValues,
      onAddCategoricalOption: _onAddPersonCategoricalOption,
      changeListener: _changeListener,
      allowAdding: _runSession == null,
      onDanglingRemove: (id) {
        setState(() {
          _danglingPersonAdjustmentValues.remove(id);
          _personAdjustmentValues.remove(id);
        });
        _changeListener();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final appRepository = context.watch<AppRepository>();
    final bikes = appRepository.bikes;
    final bikeComponents = appRepository.components.values.where(
      (component) => appRepository.componentHierarchy.bikeAt(component.id, _selectedDateTimeUtc) == _bike,
    ).toList();

    return PopScope(
      canPop: !_formHasChanges && !_isFirstRun,
      onPopInvokedWithResult: _handlePopInvoked,
      child: Scaffold(
        appBar: AppBar(
          title: switch (widget.mode) {
            SetupPageMode.add || SetupPageMode.restore => Text(context.l10n.homeAddSetup),
            SetupPageMode.edit => Text(context.l10n.setupFormEditTitle),
            SetupPageMode.nextRun => Text(
              context.l10n.setupFormRunTitle(appRepository.setupsInSession(widget.session!.id).length + 1),
            ),
          },
          actions: [
            Semantics(
              container: true,
              identifier: AutomationIds.setupFormSave,
              child: IconButton(icon: const Icon(Icons.check), onPressed: _saveSetup),
            ),
          ],
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: CustomScrollView(
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_runSession case final session?) ...[
                          TestSessionScopeCard(session: session, explanation: _sessionExplanation(session)),
                          const SizedBox(height: 16),
                        ],
                        Semantics(
                          container: true,
                          identifier: AutomationIds.setupFormName,
                          child: _nameTextFormField(),
                        ),
                        const SizedBox(height: 12),
                        Semantics(
                          container: true,
                          identifier: AutomationIds.setupFormNotes,
                          child: _notesTextFormField(),
                        ),
                        const SizedBox(height: 12),
                        _wrap(),
                      ],
                    ),
                  ),
                ),
                if (_attachmentsDirPath != null && (_attachments.isNotEmpty || _importingAttachments))
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: AttachmentStrip(
                        attachments: _attachments,
                        attachmentsDir: _attachmentsDirPath!,
                        mode: AttachmentStripMode.edit,
                        isLoading: _importingAttachments,
                        onRemove: _onAttachmentRemoved,
                        onReorder: _onAttachmentReorder,
                        onRename: _onAttachmentRenamed,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 18),
                        _bikeField(bikes: bikes),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: _tabController.length > 1
                      // Both tabs stay in the tree so their fields keep their
                      // state; the inactive one takes no space.
                      ? StickySection(
                          header: _tabBar(),
                          // Tabs of differing height change the scroll extent,
                          // which the viewport corrects by clamping the offset
                          // in one frame. Animating the size spreads that
                          // correction over the switch instead of snapping.
                          content: AnimatedSize(
                            duration: kTabScrollDuration,
                            curve: Curves.easeInOut,
                            alignment: Alignment.topCenter,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Visibility(
                                  visible: _tabIndex == 0,
                                  maintainState: true,
                                  child: KeyedSubtree(key: _bikeTabKey, child: _bikeTab(appRepository, bikeComponents)),
                                ),
                                Visibility(
                                  visible: _tabIndex == 1,
                                  maintainState: true,
                                  child: KeyedSubtree(key: _personTabKey, child: _personTab(appRepository)),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _bikeTab(appRepository, bikeComponents),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
