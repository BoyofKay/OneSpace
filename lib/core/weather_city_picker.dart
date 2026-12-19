import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';
import 'package:material_ui/material_ui.dart';

import 'device_weather_service.dart';

import 'package:onespace/l10n/phrases.dart';

/// Explicit city selection. Never touches the phone's location settings.
class WeatherCityPicker extends StatefulWidget {
  const WeatherCityPicker({super.key});
  @override
  State<WeatherCityPicker> createState() => _WeatherCityPickerState();
}

class _WeatherCityPickerState extends State<WeatherCityPicker> {
  final input = TextEditingController();
  List<WeatherCity> results = const [];
  bool searching = false;
  String? error;
  int sequence = 0;

  @override
  void dispose() {
    sequence++;
    input.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final text = input.text.trim();
    if (text.length < 2) {
      setState(() => error = 'Enter at least two letters of the city name.');
      return;
    }
    final request = ++sequence;
    setState(() {
      searching = true;
      error = null;
      results = const [];
    });
    try {
      final found = await DeviceWeatherService.search(text);
      if (!mounted || request != sequence) return;
      setState(() => results = found);
    } catch (_) {
      if (mounted && request == sequence) {
        setState(
          () => error = 'Could not search cities. Check your connection.',
        );
      }
    } finally {
      if (mounted && request == sequence) setState(() => searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: FractionallySizedBox(
          heightFactor: keyboard > 0 ? .98 : .83,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(17, 0, 17, 9),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                tt('Choose a weather city'),
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: tt('Close'),
                            icon: const SpaceIcon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      TextField(
                        controller: input,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => search(),
                        decoration: InputDecoration(
                          labelText: tt('City or city, country'),
                          hintText: tt('City name, and the country if needed'),
                          prefixIcon: const SpaceIcon(Icons.search_rounded),
                          suffixIcon: Padding(
                            padding: const EdgeInsets.all(5),
                            child: IconButton.filled(
                              tooltip: tt('Search cities'),
                              onPressed: searching ? null : search,
                              icon: const SpaceIcon(
                                Icons.arrow_forward_rounded,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 11),
                      if (searching) const LinearProgressIndicator(),
                      if (error != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            tt(error!),
                            style: TextStyle(color: c.error),
                          ),
                        ),
                      if (!searching && error == null && results.isEmpty)
                        SceneHeader(
                          title: tt('Enter a city name and search.'),
                          detail: tt(
                            'Search for any city. Choose the correct region/country '
                            'and OneSpace will remember it. No GPS permission.',
                          ),
                          icon: Icons.cloud_outlined,
                          mode: SceneMode.travel,
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(
                            tt(
                              'Search for any city. Choose the correct region/country '
                              'and OneSpace will remember it. No GPS permission.',
                            ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 17),
                sliver: SliverList.builder(
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final city = results[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: c.primaryContainer,
                            child: SpaceIcon(
                              Icons.place_outlined,
                              color: c.onPrimaryContainer,
                            ),
                          ),
                          title: Text(
                            tt(city.name),
                            style: theme.textTheme.titleMedium,
                          ),
                          subtitle: Text(
                            tt(
                              [
                                if (city.region != null) city.region!,
                                city.country,
                              ].join(' · '),
                            ),
                          ),
                          trailing: const SpaceIcon(
                            Icons.chevron_right_rounded,
                          ),
                          onTap: () => Navigator.pop(context, city),
                        ),
                      ),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 7, 18, 20),
                  child: Text(
                    tt('City search: GeoNames / Open-Meteo'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
