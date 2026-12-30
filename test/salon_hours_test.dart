import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/salon_hours.dart';

void main() {
  test('Pazar ve gece yarısı dönüştürülür, kapalı günler listelenmez', () {
    expect(
        salonHours([
          {
            'weekday': 0,
            'is_closed': false,
            'opens_at': '09:30:00',
            'closes_at': '24:00:00'
          },
          {'weekday': 1, 'is_closed': true},
          {
            'weekday': 6,
            'is_closed': false,
            'opens_at': '00:00:00',
            'closes_at': '12:00:00'
          },
        ]),
        [
          {'weekday': 7, 'opens': 570, 'closes': 1440},
          {'weekday': 6, 'opens': 0, 'closes': 720},
        ]);
  });
}
