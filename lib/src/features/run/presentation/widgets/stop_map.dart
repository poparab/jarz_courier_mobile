import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/ui/courier_theme.dart';

/// A small OSM map showing where a stop is.
///
/// `flutter_map` + OpenStreetMap tiles — no Google Maps SDK, no API key, no
/// billing account, and the same stack the POS app already uses for the leads map.
///
/// **This is for orientation, not navigation.** It answers "which side of the
/// canal is this?" in one glance. Turn-by-turn is a `url_launcher` deeplink into
/// whatever the courier already has installed; see `ContactLauncher`.
///
/// Non-interactive by default: on a scrolling detail screen a pannable map steals
/// every vertical drag, which on a phone in one hand means the courier cannot
/// scroll past it.
class StopMap extends StatelessWidget {
  const StopMap({
    super.key,
    required this.latitude,
    required this.longitude,
    this.height = 180,
    this.interactive = false,
  });

  final double latitude;
  final double longitude;
  final double height;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(latitude, longitude);

    return ClipRRect(
      borderRadius: BorderRadius.circular(CourierTheme.radius),
      child: SizedBox(
        height: height,
        child: FlutterMap(
          options: MapOptions(
            initialCenter: point,
            initialZoom: 16,
            minZoom: 4,
            maxZoom: 18,
            interactionOptions: InteractionOptions(
              flags: interactive ? InteractiveFlag.all : InteractiveFlag.none,
            ),
          ),
          children: <Widget>[
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              // OSM's tile usage policy requires an identifiable UA. An anonymous
              // client gets rate-limited or blocked, which would present as a
              // blank grey map with no error.
              userAgentPackageName: 'com.jarz.courier',
              maxZoom: 19,
            ),
            MarkerLayer(
              markers: <Marker>[
                Marker(
                  point: point,
                  width: 44,
                  height: 44,
                  alignment: Alignment.topCenter,
                  child: const Icon(
                    Icons.location_on,
                    size: 44,
                    color: CourierTheme.danger,
                    shadows: <Shadow>[
                      Shadow(
                        color: Colors.black38,
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
