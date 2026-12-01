import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/kerala_locations.dart';
import '../theme/app_colors.dart';
import '../utils/listing_format.dart';
import '../widgets/plotpost_gradient_button.dart';

/// Filters for Home and Explore. Returns (and passes to [onApply]) a map
/// with platform, deal, types, district, locality, priceRange, videoOnly,
/// minBedrooms, minArea, maxArea and areaUnit (sizes as typed, in
/// 'cents' or 'sq ft'; null = no limit).
///
/// With [countResults], the button shows how many properties match
/// ("Show 24 properties"), checked a moment after each change.
class FilterScreen extends StatefulWidget {
  const FilterScreen({
    super.key,
    this.initialPlatform = 'All',
    this.initialDeal = 'Any',
    this.initialTypes = const {},
    this.initialLocality = 'All Kozhikode',
    this.initialPriceRange = FilterScreen.anyPrice,
    this.initialVideoOnly = false,
    this.initialMinBedrooms = 0,
    this.initialMinArea,
    this.initialMaxArea,
    this.initialAreaUnit = 'cents',
    this.onApply,
    this.countResults,
  });

  /// The whole slider, in lakhs: ₹0 to ₹3 Cr. Its ends mean "no limit".
  static const RangeValues anyPrice = RangeValues(0, 300);

  final String initialPlatform;
  final String initialDeal;
  final Set<String> initialTypes;
  final String initialLocality;
  final RangeValues initialPriceRange;
  final bool initialVideoOnly;
  final int initialMinBedrooms;
  final double? initialMinArea, initialMaxArea;
  final String initialAreaUnit;
  final ValueChanged<Map<String, dynamic>>? onApply;

  /// How many properties match these values, or null if unknown.
  final Future<int?> Function(Map<String, dynamic> filters)? countResults;

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  late String _platform;
  late String _deal;
  late Set<String> _types;
  late String _locality;
  late String _district;
  RangeValues _priceRange = FilterScreen.anyPrice; // in lakhs
  bool _videoOnly = false;
  int _minBedrooms = 0;
  String _areaUnit = 'cents';
  final _minArea = TextEditingController();
  final _maxArea = TextEditingController();

  // The live count on the button.
  int? _count;
  Timer? _countTimer;
  int _countRequest = 0;

  static const List<String> _platforms = [
    'All',
    'Instagram',
    'Facebook',
    'YouTube',
    'Other', // the server's name for "anywhere else"
  ];
  static const List<String> _deals = ['Any', 'For sale', 'For rent'];
  static const List<String> _propertyTypes = [
    'Plot',
    'House',
    'Villa',
    'Flat',
    'Commercial',
  ];
  static const List<int> _bedroomChoices = [0, 1, 2, 3, 4];

  @override
  void initState() {
    super.initState();
    _platform = _platforms.contains(widget.initialPlatform)
        ? widget.initialPlatform
        : 'All';
    _deal = widget.initialDeal;
    _types = Set<String>.from(widget.initialTypes);
    _locality = widget.initialLocality;
    _district = keralaLocalities.keys.firstWhere(
      (district) =>
          _locality == allOf(district) ||
          keralaLocalities[district]!.contains(_locality),
      orElse: () => defaultDistrict,
    );
    if (_locality != allOf(_district) &&
        !keralaLocalities[_district]!.contains(_locality)) {
      _locality = allOf(_district);
    }
    // Older saved ranges (from ₹5 L) still fit the new slider.
    final start = widget.initialPriceRange.start.clamp(
      FilterScreen.anyPrice.start,
      FilterScreen.anyPrice.end,
    );
    final end = widget.initialPriceRange.end.clamp(
      start,
      FilterScreen.anyPrice.end,
    );
    _priceRange = RangeValues(start.toDouble(), end.toDouble());
    if (widget.initialPriceRange.start <= 5 &&
        widget.initialPriceRange.end >= 300) {
      _priceRange = FilterScreen.anyPrice;
    }
    _videoOnly = widget.initialVideoOnly;
    _minBedrooms = widget.initialMinBedrooms;
    _areaUnit = widget.initialAreaUnit == 'sq ft' ? 'sq ft' : 'cents';
    if (widget.initialMinArea != null)
      _minArea.text = plainNumber(widget.initialMinArea!);
    if (widget.initialMaxArea != null)
      _maxArea.text = plainNumber(widget.initialMaxArea!);
    _recount(now: true);
  }

  @override
  void dispose() {
    _countTimer?.cancel();
    _minArea.dispose();
    _maxArea.dispose();
    super.dispose();
  }

  /// A change, then a fresh count.
  void _update(VoidCallback change) {
    setState(change);
    _recount();
  }

  /// Asks how many properties match, a moment after the last change (so
  /// dragging the slider doesn't send a request for every step). Answers
  /// that arrive after a newer question are ignored.
  void _recount({bool now = false}) {
    final countResults = widget.countResults;
    if (countResults == null) return;
    _countTimer?.cancel();
    if (_areaProblem != null) return;
    _countTimer = Timer(Duration(milliseconds: now ? 0 : 400), () async {
      final request = ++_countRequest;
      final count = await countResults(_values);
      if (!mounted || request != _countRequest) return;
      setState(() => _count = count);
    });
  }

  // A size field: null when empty, not a number, or 0.
  double? _sizeOf(TextEditingController field) {
    final value = double.tryParse(field.text.trim());
    return value == null || value <= 0 ? null : value;
  }

  String? get _areaProblem {
    final min = _sizeOf(_minArea), max = _sizeOf(_maxArea);
    return min != null && max != null && min > max
        ? 'Max is smaller than min'
        : null;
  }

  /// Cents <-> sq ft, converting what's typed so it means the same size.
  void _changeAreaUnit(String unit) {
    if (unit == _areaUnit) return;
    String convert(TextEditingController field) {
      final value = _sizeOf(field);
      if (value == null) return field.text;
      return unit == 'sq ft'
          ? '${(value * sqftPerCent).round()}'
          : plainNumber(((value / sqftPerCent) * 10).round() / 10);
    }

    _update(() {
      _minArea.text = convert(_minArea);
      _maxArea.text = convert(_maxArea);
      _areaUnit = unit;
    });
  }

  String get _sizeNote {
    final min = _sizeOf(_minArea), max = _sizeOf(_maxArea);
    if (min == null && max == null) return 'Any size';
    if (min != null && max != null)
      return '${plainNumber(min)} – ${plainNumber(max)} $_areaUnit';
    return min != null
        ? 'From ${plainNumber(min)} $_areaUnit'
        : 'Up to ${plainNumber(max!)} $_areaUnit';
  }

  String get _buttonText {
    final count = _count;
    if (count == null) return 'Show properties';
    if (count == 0) return 'No properties match';
    return 'Show ${groupIndian(count)} ${count == 1 ? 'property' : 'properties'}';
  }

  void _resetFilters() {
    _update(() {
      _platform = 'All';
      _deal = 'Any';
      _types.clear();
      _district = defaultDistrict;
      _locality = allOf(defaultDistrict);
      _priceRange = FilterScreen.anyPrice;
      _videoOnly = false;
      _minBedrooms = 0;
      _areaUnit = 'cents';
      _minArea.clear();
      _maxArea.clear();
    });
  }

  Map<String, dynamic> get _values => <String, dynamic>{
    'platform': _platform,
    'deal': _deal,
    'types': _types,
    'district': _district,
    'locality': _locality,
    'priceRange': _priceRange,
    'videoOnly': _videoOnly,
    'minBedrooms': _minBedrooms,
    'minArea': _sizeOf(_minArea),
    'maxArea': _sizeOf(_maxArea),
    'areaUnit': _areaUnit,
  };

  void _applyFilters() {
    if (_areaProblem != null) return;
    final filterData = _values;
    widget.onApply?.call(filterData);
    Navigator.pop(context, filterData);
  }

  // 0 -> "₹0", 45 -> "₹45 L", 150 -> "₹1.5 Cr", 300 -> "₹3 Cr"
  String _lakhs(double value) {
    if (value <= 0) return '₹0';
    if (value >= 100) {
      final crore = value / 100;
      return '₹${crore == crore.roundToDouble() ? crore.round() : crore.toStringAsFixed(1)} Cr';
    }
    return '₹${value.round()} L';
  }

  String get _priceText {
    final end = _priceRange.end >= FilterScreen.anyPrice.end
        ? '${_lakhs(FilterScreen.anyPrice.end)}+'
        : _lakhs(_priceRange.end);
    return '${_lakhs(_priceRange.start)} – $end';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final hairline = dark ? const Color(0x14FFFFFF) : colors.outline;
    final areas = [allOf(_district), ...keralaLocalities[_district]!];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Close',
          icon: Icon(Icons.close_rounded, color: colors.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Filters',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: _resetFilters,
            child: Text(
              'Reset',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: plotPostTextAccent(context, colors.primary),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _label('Property type', 'Pick one or more'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in _propertyTypes)
                _choice(
                  type,
                  _types.contains(type),
                  () => _update(() {
                    if (!_types.remove(type)) _types.add(type);
                  }),
                ),
            ],
          ),

          _label('Sale or rent'),
          _segmented(
            [for (final deal in _deals) (deal == 'Any' ? 'Any' : deal, deal)],
            _deal,
            (value) => _update(() => _deal = value),
          ),

          _label('District'),
          DropdownButtonFormField<String>(
            value: _district,
            isExpanded: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.map_outlined, size: 20),
            ),
            items: [
              for (final district in keralaLocalities.keys)
                DropdownMenuItem(value: district, child: Text(district)),
            ],
            onChanged: (value) {
              if (value == null || value == _district) return;
              _update(() {
                _district = value;
                _locality = allOf(value);
              });
            },
          ),

          _label('Area'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final area in areas)
                _choice(
                  area == allOf(_district) ? 'All areas' : area,
                  _locality == area,
                  () => _update(() => _locality = area),
                ),
            ],
          ),

          if (_deal != 'For rent') ...[
            _label('Price', _priceText),
            RangeSlider(
              values: _priceRange,
              min: FilterScreen.anyPrice.start,
              max: FilterScreen.anyPrice.end,
              divisions: 60,
              labels: RangeLabels(
                _lakhs(_priceRange.start),
                _lakhs(_priceRange.end),
              ),
              semanticFormatterCallback: (value) => _lakhs(value),
              onChanged: (values) => _update(() => _priceRange = values),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Text(
                    '₹0',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '₹3 Cr+',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Rent prices are per month, so the price filter is for sale listings.',
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ),

          _label('Size', _sizeNote),
          _segmented(
            const [('Cents', 'cents'), ('Sq ft', 'sq ft')],
            _areaUnit,
            _changeAreaUnit,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _sizeField(_minArea, 'Min size')),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
                child: Text(
                  'to',
                  style: TextStyle(
                    fontSize: 14,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: _sizeField(_maxArea, 'Max size', error: _areaProblem),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Plots are usually listed in cents, houses and flats in sq ft. 1 cent = 435.6 sq ft.',
              style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
            ),
          ),

          _label('Bedrooms'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final count in _bedroomChoices)
                _choice(
                  count == 0 ? 'Any' : '$count+',
                  _minBedrooms == count,
                  () => _update(() => _minBedrooms = count),
                ),
            ],
          ),

          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1A1A1A) : colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: hairline),
            ),
            child: SwitchListTile(
              value: _videoOnly,
              onChanged: (value) => _update(() => _videoOnly = value),
              title: const Text(
                'Videos only',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Video tours from YouTube, Instagram and Facebook',
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),

          _label('Where it was posted'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final platform in _platforms)
                _choice(
                  platform == 'All' ? 'Anywhere' : platform,
                  _platform == platform,
                  () => _update(() => _platform = platform),
                ),
            ],
          ),
        ],
      ),
      // One button, always in reach.
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(top: BorderSide(color: hairline)),
          ),
          child: PlotPostGradientButton(
            height: 50,
            borderRadius: 12,
            onPressed: _areaProblem == null ? _applyFilters : null,
            // Read out when the count changes.
            child: Semantics(liveRegion: true, child: Text(_buttonText)),
          ),
        ),
      ),
    );
  }

  /// Min or max size: numbers with up to two decimals.
  Widget _sizeField(
    TextEditingController controller,
    String hint, {
    String? error,
  }) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?')),
      ],
      textInputAction: TextInputAction.done,
      onChanged: (_) => _update(() {}),
      decoration: InputDecoration(
        hintText: hint,
        suffixText: _areaUnit,
        errorText: error,
        errorMaxLines: 2,
      ),
    );
  }

  /// A section label above its controls, with an optional note on the right.
  Widget _label(String text, [String? note]) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
          const Spacer(),
          if (note != null)
            Text(
              note,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colors.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }

  /// A pill that's orange when picked.
  Widget _choice(String label, bool selected, VoidCallback onTap) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? colors.primary.withValues(alpha: dark ? 0.16 : 0.12)
                : (dark ? const Color(0xFF1A1A1A) : colors.surface),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? colors.primary
                  : (dark ? const Color(0x14FFFFFF) : colors.outline),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected
                  ? plotPostTextAccent(context, colors.primary)
                  : colors.onSurface.withValues(alpha: 0.85),
            ),
          ),
        ),
      ),
    );
  }

  /// Side-by-side options where exactly one is picked.
  Widget _segmented(
    List<(String, String)> options,
    String value,
    ValueChanged<String> onChanged,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A1A1A) : const Color(0xFFEFEAE3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: dark ? const Color(0x14FFFFFF) : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          for (final (label, option) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == option,
                label: label,
                onTap: () => onChanged(option),
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => onChanged(option),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: value == option
                          ? (dark ? const Color(0xFF2A2A2A) : colors.surface)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: value == option
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: value == option
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
