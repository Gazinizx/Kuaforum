// Postgres uses Sunday = 0 and time values. Widgets use ISO days and minutes.
List<Map<String, dynamic>> salonHours(Iterable<dynamic> rows) {
  int minutes(String time) {
    final parts = time.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  return [
    for (final row in rows)
      if (row['is_closed'] != true)
        {
          'weekday': row['weekday'] == 0 ? 7 : row['weekday'],
          'opens': minutes(row['opens_at']),
          'closes': minutes(row['closes_at'])
        }
  ];
}

const salonHoursColumns = 'weekday,opens_at,closes_at,is_closed';
const salonServiceColumns =
    'id,name,price,minutes:duration_minutes,active:is_active,staff_ids';
