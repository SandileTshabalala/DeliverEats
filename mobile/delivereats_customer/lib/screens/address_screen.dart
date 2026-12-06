import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

/// Add a delivery address: use where the phone is, or search, then put the pin
/// exactly on the house (many kasi addresses have no street number, so the pin
/// is what the driver follows). Returns the new address id.
class AddressScreen extends StatefulWidget {
  const AddressScreen({super.key, this.existing});
  /// set = fix this address (move the pin, change the directions)
  final Address? existing;

  @override
  State<AddressScreen> createState() => _AddressScreenState();
}

class _AddressScreenState extends State<AddressScreen> {
  final _api = ApiClient.instance;
  final _map = MapController();
  final _search = TextEditingController();
  final _instructions = TextEditingController();
  LatLng? _pin;
  String? _described;
  List<Map<String, dynamic>> _results = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _pin = LatLng(existing.lat, existing.lng);
      _described = existing.text;
      _instructions.text = existing.instructions ?? '';
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() => _busy = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) showDone(context, 'Switch on location (GPS) on your phone, or search for your address.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        if (mounted) showDone(context, 'Location is not allowed. Search for your address instead.');
        return;
      }
      final position = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      await _place(LatLng(position.latitude, position.longitude));
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _find() async {
    final text = _search.text.trim();
    if (text.length < 3) return;
    setState(() => _busy = true);
    try {
      final list = await _api.get('/addresses/geocode', query: {'q': text}) as List;
      setState(() => _results = [for (final r in list) r as Map<String, dynamic>]);
      if (_results.isEmpty && mounted) showDone(context, 'Nothing found. Try the suburb or a landmark, or use your location.');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _place(LatLng point, {String? known}) async {
    setState(() {
      _pin = point;
      _results = [];
      _described = known;
    });
    _map.move(point, 17);
    if (known == null) {
      try {
        final place = await _api.get('/addresses/reverse-geocode', query: {'lat': point.latitude, 'lng': point.longitude}) as Map<String, dynamic>;
        if (mounted) setState(() => _described = place['display_name'] as String?);
      } catch (_) {
        // the pin alone is enough: the server describes it when saving
      }
    }
  }

  Future<void> _save() async {
    final pin = _pin;
    if (pin == null) return;
    setState(() => _busy = true);
    try {
      final auth = context.read<AuthSession>();
      final existing = widget.existing;
      final body = {
        'latitude': pin.latitude,
        'longitude': pin.longitude,
        'instructions': _instructions.text.trim().isEmpty ? null : _instructions.text.trim(),
        'is_default': existing?.isDefault ?? (auth.user?.addresses ?? []).isEmpty,
      };
      final saved = (existing == null
          ? await _api.post('/addresses', body: body)
          : await _api.put('/addresses/${existing.id}', body: body)) as Map<String, dynamic>;
      await auth.refreshUser();
      if (mounted) Navigator.of(context).pop(saved['id'].toString());
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? 'Delivery address' : 'Change address')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(
          onPressed: _busy ? null : _useMyLocation,
          icon: const Icon(Icons.my_location),
          label: const Text('Use where I am now'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _find(),
          decoration: InputDecoration(
            hintText: 'Or search: street, suburb, landmark',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(tooltip: 'Search', onPressed: _busy ? null : _find, icon: const Icon(Icons.arrow_forward)),
          ),
        ),
        for (final result in _results)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.place_outlined),
            title: Text(result['display_name']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => _place(
              LatLng(double.parse('${result['lat']}'), double.parse('${result['lon']}')),
              known: result['display_name']?.toString(),
            ),
          ),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 260,
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _pin ?? const LatLng(-26.2041, 28.0473), // Johannesburg until we know better
                initialZoom: _pin == null ? 10 : 17,
                onTap: (_, point) => _place(point),
              ),
              children: [
                TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'co.delivereats.delivereats_customer'),
                if (_pin != null)
                  MarkerLayer(markers: [
                    Marker(point: _pin!, width: 44, height: 44, alignment: Alignment.topCenter,
                        child: const Icon(Icons.location_on, size: 44, color: Brand.orangeDark)),
                  ]),
                const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(_pin == null ? 'Find your address, then tap the map to put the pin on your gate.' : 'Not exactly right? Tap the map on your gate.',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        if (_described != null) ...[
          const SizedBox(height: 12),
          Text(_described!, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _instructions,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Directions for the driver (optional)', hintText: 'e.g. Blue gate next to the spaza, house 1234'),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(onPressed: _pin == null || _busy ? null : _save, child: const Text('Save address')),
        ),
      ),
    );
  }
}
