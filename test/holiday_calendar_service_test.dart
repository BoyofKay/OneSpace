import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onespace/features/calendar/holiday_calendar_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('Saudi civic days are date-only', () {
    final days = HolidayCatalog.saudiCivicDays(2027);
    expect(days.map((x) => x.dayKey), ['2027-02-22', '2027-09-23']);
    expect(days.every((x) => x.country == 'SA'), true);
  });
  test(
    'R69: built-in Saudi and Egypt calendars include the Eids, marked expected',
    () {
      final sa = HolidayCatalog.builtInDays(2026, 'SA');
      expect(
        sa.map((d) => d.dayKey),
        containsAll([
          '2026-02-22',
          '2026-03-20',
          '2026-05-26',
          '2026-05-27',
          '2026-09-23',
        ]),
      );
      expect(
        sa
            .where((d) => d.name.startsWith('Eid'))
            .every((d) => d.name.contains('expected')),
        true,
      );
      final eg = HolidayCatalog.builtInDays(2026, 'EG');
      expect(
        eg.any((d) => d.name == 'Sham el-Nessim' && d.dayKey == '2026-04-13'),
        true,
      );
      expect(eg.any((d) => d.dayKey == '2026-01-07'), true);
      expect(HolidayCatalog.builtInDays(2040, 'SA').length, 2);
    },
  );
  test('R69: orthodox Easter and time zone countries', () {
    expect(HolidayCatalog.orthodoxEaster(2025), DateTime(2025, 4, 20));
    expect(HolidayCatalog.orthodoxEaster(2027), DateTime(2027, 5, 2));
    expect(HolidayCatalog.countryForTimeZone('Asia/Riyadh'), 'SA');
    expect(HolidayCatalog.countryForTimeZone('America/New_York'), 'US');
    expect(HolidayCatalog.countryForTimeZone('America/Toronto'), 'CA');
    expect(HolidayCatalog.countryForTimeZone('Asia/Tokyo'), 'JP');
    expect(HolidayCatalog.countryForTimeZone('Antarctica/Casey'), isNull);
  });
  test(
    'Holiday feed ignores subdivision-only dates and optional observances',
    () {
      final result = HolidayCatalog.parseNager(
        '[{"date":"2026-11-26","name":"Thanksgiving","global":true,"types":["Public"]},'
            '{"date":"2026-11-27","name":"State day","global":false,"types":["Public"]},'
            '{"date":"2026-12-01","name":"Optional","global":true,"types":["Observance"]}]',
        'US',
        2026,
      );
      expect(result.length, 1);
      expect(result.single.name, 'Thanksgiving');
    },
  );
  test('Nager v4 response includes only national public holidays', () {
    final result = HolidayCatalog.parseNager(
      '[{"date":"2026-12-25","name":"Christmas Day","nationalHoliday":true,'
          '"holidayTypes":["Public"]},{"date":"2026-12-26","name":"Regional holiday",'
          '"nationalHoliday":false,"holidayTypes":["Public"]}]',
      'US',
      2026,
    );
    expect(result.map((e) => e.name), ['Christmas Day']);
  });
  test('One provider outage does not hide other country holidays', () async {
    final client = MockClient((request) async {
      if (request.url.path.contains('/US/')) {
        return http.Response(
          '[{"date":"2026-11-26","name":"Thanksgiving",'
          '"nationalHoliday":true,"holidayTypes":["Public"]}]',
          200,
        );
      }
      return http.Response('Unavailable', 503);
    });
    final service = HolidayCalendarService(client: client);
    final result = await service.forYearDetailed(2026, {'US', 'GB', 'SA'});
    expect(result.unavailableCountries, ['GB']);
    expect(result.days.any((d) => d.country == 'US'), true);
    expect(
      result.days.where((d) => d.country == 'SA').length,
      HolidayCatalog.builtInDays(2026, 'SA').length,
    );
  });
  test('Holidays stay on the phone and survive an outage', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    var asked = 0, down = false;
    HolidayCalendarService restarted() => HolidayCalendarService(
      client: MockClient((_) async {
        asked++;
        return down
            ? http.Response('Unavailable', 503)
            : http.Response(
                '[{"date":"2026-11-26","name":"Thanksgiving",'
                '"nationalHoliday":true,"holidayTypes":["Public"]}]',
                200,
              );
      }),
    );
    Future<int> shown() async =>
        (await restarted().forYear(2026, {'US'})).length;
    expect(await shown(), 1);
    expect(await shown(), 1);
    expect(asked, 1);

    // Old: asked again, and still shown when the source is down.
    final prefs = SharedPreferencesAsync();
    final key = (await prefs.getKeys()).single;
    await prefs.setString(
      key,
      (await prefs.getString(key))!.replaceFirst(RegExp(r'\d+'), '1000'),
    );
    down = true;
    expect(await shown(), 1);
    expect(asked, 3);
  });
  test('Wrong-year entries cannot leak into calendar overlay', () {
    expect(
      HolidayCatalog.parseNager(
        '[{"date":"2027-01-01","name":"New Year","global":true,"types":["Public"]}]',
        'US',
        2026,
      ),
      isEmpty,
    );
  });
}
