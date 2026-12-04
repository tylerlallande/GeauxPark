import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/sample_parking_lots.dart';
import 'l10n/app_localizations.dart';
import 'models/parking_lot.dart';
import 'models/parking_details.dart';
import 'models/parking_permit.dart';
import 'models/parking_availability.dart';
import 'repositories/bundled_parking_repository.dart';
import 'repositories/api_parking_repository.dart';
import 'repositories/local_occupancy_report_repository.dart';
import 'repositories/parking_repository.dart';
import 'screens/home_screen.dart';
import 'screens/parking_details_screen.dart';
import 'screens/parking_map_screen.dart';
import 'screens/permit_preferences_screen.dart';
import 'screens/saved_screen.dart';
import 'utils/app_diagnostics.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.parkingRepository = const BundledParkingRepository(),
  });

  final ParkingRepository parkingRepository;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _tabCount = 4;
  int _selectedIndex = 0;
  final PageController _pageController = PageController();
  static const _savedLotsKey = 'saved_parking_lot_ids';
  static const _parkingPermitsKey = 'selected_parking_permit_ids';
  SharedPreferences? _preferences;
  Set<String> _savedLotIds = {};
  List<ParkingLot> _parkingLots = sampleParkingLots;
  Set<ParkingPermit> _selectedPermits = {};
  Map<String, OccupancyReport> _occupancyReports = {};
  final _sharedReports = ValueNotifier<Map<String, OccupancyReport>>({});
  Timer? _availabilityTimer;
  bool _refreshingAvailability = false;
  int _availabilityRevision = 0;
  String? _reporterId;
  bool _saving = false;
  bool _savingPermits = false;
  final Set<String> _savingReportLotIds = {};
  bool _loadFailed = false;
  ParkingDataStatus? _dataStatus;
  ValueListenable<ParkingDataStatus>? _dataStatusListenable;
  String? _mapDirectionsLotId;
  LatLng? _mapDirectionsOrigin;
  int? _swipePointer;
  Offset? _swipeStartPosition;
  DateTime? _swipeStartTime;

  @override
  void initState() {
    super.initState();
    _bindDataStatus(widget.parkingRepository);
    _loadSavedLots();
    _loadParkingLots();
    if (widget.parkingRepository is ApiParkingRepository) {
      unawaited(_refreshAvailability());
      _availabilityTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => unawaited(_refreshAvailability()),
      );
    }
  }

  Future<void> _refreshAvailability() async {
    final repository = widget.parkingRepository;
    if (repository is! ApiParkingRepository ||
        _refreshingAvailability ||
        _savingReportLotIds.isNotEmpty) {
      return;
    }
    _refreshingAvailability = true;
    final revision = _availabilityRevision;
    try {
      final reports = await repository.fetchAvailability();
      if (mounted && revision == _availabilityRevision) {
        _applySharedReports(reports);
      }
    } on Exception {
      if (mounted &&
          revision == _availabilityRevision &&
          _occupancyReports.isNotEmpty) {
        _applySharedReports({});
      }
    } finally {
      _refreshingAvailability = false;
    }
  }

  void _applySharedReports(Map<String, OccupancyReport> reports) {
    setState(() => _occupancyReports = reports);
    _sharedReports.value = reports;
  }

  Future<String> _getReporterId(SharedPreferences preferences) async {
    final existing =
        _reporterId ?? preferences.getString('availability_reporter');
    if (existing != null) return existing;
    final random = Random.secure();
    final id = List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    _reporterId = id;
    await preferences.setString('availability_reporter', id);
    return id;
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parkingRepository != widget.parkingRepository) {
      _unbindDataStatus();
      _bindDataStatus(widget.parkingRepository);
    }
  }

  void _bindDataStatus(ParkingRepository repository) {
    if (repository is ParkingDataStatusProvider) {
      _dataStatus = (repository as ParkingDataStatusProvider).dataStatus;
    }
    if (repository is ParkingDataStatusListenableProvider) {
      _dataStatusListenable =
          (repository as ParkingDataStatusListenableProvider)
              .dataStatusListenable;
      _dataStatusListenable!.addListener(_handleDataStatusChanged);
    }
  }

  void _handleDataStatusChanged() {
    final listenable = _dataStatusListenable;
    if (!mounted || listenable == null) return;
    setState(() => _dataStatus = listenable.value);
  }

  void _unbindDataStatus() {
    _dataStatusListenable?.removeListener(_handleDataStatusChanged);
    _dataStatusListenable = null;
  }

  Future<void> _loadParkingLots() async {
    try {
      final lots = await widget.parkingRepository.fetchParkingLots();
      if (!mounted || lots.isEmpty) return;
      setState(() {
        _parkingLots = lots;
        final repository = widget.parkingRepository;
        if (repository is ParkingDataStatusProvider) {
          _dataStatus = (repository as ParkingDataStatusProvider).dataStatus;
        }
      });
    } on Exception catch (error, stackTrace) {
      recordAppError('Failed to load parking catalog', error, stackTrace);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).usingOfflineData)),
      );
    }
  }

  Future<void> _loadSavedLots() async {
    setState(() => _loadFailed = false);
    try {
      final preferences = await SharedPreferences.getInstance();
      final ids = preferences.getStringList(_savedLotsKey) ?? [];
      final permits = (preferences.getStringList(_parkingPermitsKey) ?? [])
          .map(parkingPermitFromId)
          .whereType<ParkingPermit>()
          .toSet();
      final reports = await LocalOccupancyReportRepository(preferences)
          .loadReports();
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        _savedLotIds = ids.toSet();
        _selectedPermits = permits;
        if (widget.parkingRepository is! ApiParkingRepository) {
          _occupancyReports = reports;
        }
      });
    } on Exception catch (error, stackTrace) {
      recordAppError('Failed to load local app state', error, stackTrace);
      if (!mounted) return;
      setState(() => _loadFailed = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).savedParkingLoadError),
          action: SnackBarAction(
            label: AppLocalizations.of(context).retry,
            onPressed: _loadSavedLots,
          ),
        ),
      );
    }
  }

  Future<bool> _updateParkingPermits(Set<ParkingPermit> permits) async {
    final preferences = _preferences;
    if (preferences == null || _savingPermits) return false;
    setState(() => _savingPermits = true);
    try {
      final ids = permits.map((permit) => permit.id).toList()..sort();
      final saved = await preferences.setStringList(_parkingPermitsKey, ids);
      if (!saved) throw Exception('Could not save parking permits');
      if (!mounted) return false;
      setState(() => _selectedPermits = {...permits});
      return true;
    } on Exception catch (error, stackTrace) {
      recordAppError('Failed to update parking permits', error, stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).permitUpdateError),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _savingPermits = false);
    }
  }

  Future<bool> _toggleSaved(ParkingLot lot) async {
    final preferences = _preferences;
    if (preferences == null || _saving) return false;
    final nextIds = {..._savedLotIds};
    if (!nextIds.remove(lot.id)) nextIds.add(lot.id);
    setState(() => _saving = true);
    try {
      final saved = await preferences.setStringList(
        _savedLotsKey,
        nextIds.toList()..sort(),
      );
      if (!saved) throw Exception('Could not save parking');
      if (!mounted) return false;
      setState(() => _savedLotIds = nextIds);
      return true;
    } on Exception catch (error, stackTrace) {
      recordAppError('Failed to update saved parking', error, stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).savedParkingUpdateError),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _submitOccupancyReport(
    ParkingLot lot,
    ParkingAvailabilityStatus status,
    String? tip,
  ) async {
    final preferences = _preferences;
    if (preferences == null || _savingReportLotIds.contains(lot.id)) {
      return false;
    }
    setState(() => _savingReportLotIds.add(lot.id));
    final report = OccupancyReport(
      lotId: lot.id,
      status: status,
      reportedAt: DateTime.now(),
      tip: tip,
    );
    try {
      final repository = widget.parkingRepository;
      if (repository is ApiParkingRepository) {
        final revision = ++_availabilityRevision;
        final reporter = await _getReporterId(preferences);
        final reports = await repository.submitAvailability(report, reporter);
        if (!mounted) return false;
        if (revision == _availabilityRevision) _applySharedReports(reports);
      } else {
        await LocalOccupancyReportRepository(preferences).saveReport(report);
        if (!mounted) return false;
        setState(
          () => _occupancyReports = {..._occupancyReports, lot.id: report},
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).reportedAs(lot.name, status.label),
          ),
        ),
      );
      return true;
    } on Exception catch (error, stackTrace) {
      recordAppError('Failed to save availability report', error, stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).availabilityReportError),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _savingReportLotIds.remove(lot.id));
    }
  }

  void _openParkingDetails(ParkingLot lot) {
    Navigator.of(context).push(
      _smoothRoute(
        ValueListenableBuilder(
          valueListenable: _sharedReports,
          builder: (context, reports, _) => ParkingDetailsScreen(
            lot: lot,
            repository: widget.parkingRepository,
            initiallySaved: _savedLotIds.contains(lot.id),
            onToggleSaved: _preferences == null ? null : _toggleSaved,
            onOpenMapDirections: _openMapDirections,
            selectedPermits: _selectedPermits,
            occupancyReport: widget.parkingRepository is ApiParkingRepository
                ? reports[lot.id]
                : _occupancyReports[lot.id],
            onReportAvailability: _preferences == null
                ? null
                : _submitOccupancyReport,
          ),
        ),
      ),
    );
  }

  void _openMapDirections((ParkingDetails, LatLng) request) {
    Navigator.of(context).pop();
    setState(() {
      _mapDirectionsLotId = request.$1.lotId;
      _mapDirectionsOrigin = request.$2;
    });
    _selectTab(1);
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    if (!_pageController.hasClients) {
      setState(() => _selectedIndex = index);
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _startSwipe(PointerDownEvent event) {
    // The map and its filter chips own horizontal gestures on this tab.
    if (_selectedIndex == 1) {
      _resetSwipe();
      return;
    }
    _swipePointer = event.pointer;
    _swipeStartPosition = event.position;
    _swipeStartTime = DateTime.now();
  }

  void _finishSwipe(PointerUpEvent event) {
    if (_swipePointer != event.pointer ||
        _swipeStartPosition == null ||
        _swipeStartTime == null) {
      _resetSwipe();
      return;
    }
    final delta = event.position - _swipeStartPosition!;
    final elapsed = DateTime.now().difference(_swipeStartTime!);
    _resetSwipe();

    final isDeliberateHorizontalSwipe =
        delta.dx.abs() >= 140 &&
        delta.dx.abs() > delta.dy.abs() * 1.5 &&
        elapsed <= const Duration(milliseconds: 700);
    if (!isDeliberateHorizontalSwipe) return;

    final nextIndex = delta.dx < 0
        ? (_selectedIndex + 1).clamp(0, _tabCount - 1)
        : (_selectedIndex - 1).clamp(0, _tabCount - 1);
    _selectTab(nextIndex);
  }

  void _resetSwipe() {
    _swipePointer = null;
    _swipeStartPosition = null;
    _swipeStartTime = null;
  }

  @override
  void dispose() {
    _availabilityTimer?.cancel();
    _sharedReports.dispose();
    _unbindDataStatus();
    _pageController.dispose();
    super.dispose();
  }

  Route<void> _smoothRoute(Widget page) {
    return PageRouteBuilder<void>(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.025),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  List<NavigationDestination> _destinations(AppLocalizations strings) => [
    NavigationDestination(
      icon: const Icon(Icons.home_outlined),
      selectedIcon: const Icon(Icons.home_rounded),
      label: strings.homeTab,
    ),
    NavigationDestination(
      icon: const Icon(Icons.map_outlined),
      selectedIcon: const Icon(Icons.map_rounded),
      label: strings.mapTab,
    ),
    NavigationDestination(
      icon: const Icon(Icons.bookmark_border_rounded),
      selectedIcon: const Icon(Icons.bookmark_rounded),
      label: strings.savedTab,
    ),
    NavigationDestination(
      icon: const Icon(Icons.person_outline_rounded),
      selectedIcon: const Icon(Icons.person_rounded),
      label: strings.profileTab,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final destinations = _destinations(strings);
    final screens = <Widget>[
      HomeScreen(
        lots: _parkingLots,
        savedLotIds: _savedLotIds,
        onToggleSaved: _preferences == null || _saving ? null : _toggleSaved,
        onLotSelected: _openParkingDetails,
        selectedPermits: _selectedPermits,
        occupancyReports: _occupancyReports,
        onManagePermits: () => _selectTab(3),
      ),
      ParkingMapScreen(
        lots: _parkingLots,
        savedLotIds: _savedLotIds,
        onLotSelected: _openParkingDetails,
        selectedPermits: _selectedPermits,
        directionsLotId: _mapDirectionsLotId,
        directionsOrigin: _mapDirectionsOrigin,
        occupancyReports: _occupancyReports,
        onReportAvailability: _preferences == null
            ? null
            : _submitOccupancyReport,
      ),
      SavedScreen(
        lots: _parkingLots,
        savedLotIds: _savedLotIds,
        isLoading: _preferences == null,
        loadFailed: _loadFailed,
        onRetry: _loadSavedLots,
        onToggleSaved: _preferences == null || _saving ? null : _toggleSaved,
        onBrowseParking: () => _selectTab(0),
        onLotSelected: _openParkingDetails,
        selectedPermits: _selectedPermits,
        occupancyReports: _occupancyReports,
      ),
      PermitPreferencesScreen(
        selectedPermits: _selectedPermits,
        isLoading: _preferences == null || _savingPermits,
        onSelectionChanged: _preferences == null ? null : _updateParkingPermits,
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (_dataStatus != null) _ParkingDataBanner(status: _dataStatus!),
            Expanded(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _startSwipe,
                onPointerUp: _finishSwipe,
                onPointerCancel: (_) => _resetSwipe(),
                child: PageView.builder(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: screens.length,
                  onPageChanged: (index) =>
                      setState(() => _selectedIndex = index),
                  itemBuilder: (context, index) => _KeepAliveTab(
                    active: index == _selectedIndex,
                    child: screens[index],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        destinations: destinations,
        onDestinationSelected: _selectTab,
      ),
    );
  }
}

class _ParkingDataBanner extends StatelessWidget {
  const _ParkingDataBanner({required this.status});

  final ParkingDataStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isLive = status.isLive;
    final message = switch (status.mode) {
      ParkingDataMode.live => AppLocalizations.of(context).liveParkingConnected,
      ParkingDataMode.offlineReference => AppLocalizations.of(
        context,
      ).serverUnavailableReferenceData,
    };
    return Semantics(
      liveRegion: true,
      label: message,
      child: Container(
        width: double.infinity,
        color: isLive ? colors.tertiaryContainer : colors.secondaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isLive ? Icons.cloud_done_outlined : Icons.info_outline_rounded,
              size: 18,
              color: isLive
                  ? colors.onTertiaryContainer
                  : colors.onSecondaryContainer,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: isLive
                      ? colors.onTertiaryContainer
                      : colors.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeepAliveTab extends StatefulWidget {
  const _KeepAliveTab({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TickerMode(
      enabled: widget.active,
      child: RepaintBoundary(child: widget.child),
    );
  }
}
