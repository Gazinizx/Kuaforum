import 'salon_hours.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/kuaforum_feed_repository.dart';
import 'main.dart' show InlineFeedVideo;
import 'salon_theme.dart';

typedef _Row = Map<String, dynamic>;
typedef SalonInfo = ({_Row salon, List<_Row> staff, List<_Row> reviews});
const _accent = Color(0xff8e2947);
const _blush = Color(0xfff7dde3);
const _weekdays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
const _months = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];
const _columns = 'id,name,address,logo_url,is_temporarily_closed,'
    'salon_services:services($salonServiceColumns),'
    'business_hours($salonHoursColumns)';

_Row _adaptSalon(_Row row) => {
      ...row,
      'salon_hours': salonHours(row['business_hours'] as List),
    };

String _price(num amount) =>
    '₺${amount.toStringAsFixed(amount % 1 == 0 ? 0 : 2).replaceAll('.', ',')}';
String _date(DateTime d) =>
    '${d.day} ${_months[d.month - 1]} ${_weekdays[d.weekday - 1]}';
String _isoDay(DateTime d) => d.toIso8601String().split('T').first;

// Calendar dates and slot labels always use Turkey's UTC+03 wall clock.
DateTime _istanbul(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 3));
String salonSlotLabel(DateTime instant) =>
    _istanbul(instant).toIso8601String().substring(11, 16);

List<_Row> _services(_Row row) => (row['salon_services'] as List)
    .cast<_Row>()
    .where((s) => s['active'] == true)
    .toList()
  ..sort((a, b) => (a['price'] as num).compareTo(b['price'] as num));

String _normalize(String value) => value
    .replaceAll('İ', 'i')
    .toLowerCase()
    .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
    .replaceAll('ı', 'i')
    .replaceAll('ş', 's')
    .replaceAll('ç', 'c')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ğ', 'g')
    .replaceAll('â', 'a')
    .replaceAll('î', 'i')
    .replaceAll('û', 'u');

bool salonOpenAt(_Row salon, DateTime instant) {
  if (salon['is_temporarily_closed'] == true) return false;
  final local = _istanbul(instant);
  final minute = local.hour * 60 + local.minute;
  return (salon['salon_hours'] as List? ?? []).any((h) =>
      h['weekday'] == local.weekday &&
      h['opens'] <= minute &&
      minute < h['closes']);
}

// Reuse the matching services for both sorting and the displayed price.
List<_Row>? _matchedServices(_Row salon, String term, num? maxPrice) {
  final address = _normalize('${salon['name']} ${salon['address'] ?? ''}');
  final terms = _normalize(term.trim()).split(RegExp(r'\s+'));
  final addressMatch = terms.every(address.contains);
  final services = _services(salon)
      .where((s) =>
          (maxPrice == null || (s['price'] as num) <= maxPrice) &&
          (addressMatch ||
              terms.every(_normalize("$address ${s['name']}").contains)))
      .toList();
  return services.isNotEmpty || (addressMatch && maxPrice == null)
      ? services
      : null;
}

bool matchesSalon(_Row salon, String term, {num? maxPrice}) =>
    _matchedServices(salon, term, maxPrice) != null;

enum _Sort {
  name('Salon adı'),
  low('Fiyat artan'),
  high('Fiyat azalan');

  const _Sort(this.label);
  final String label;
}

class SalonRepository {
  const SalonRepository();
  SupabaseClient get _db => Supabase.instance.client;

  Future<List<KuaforumFeedPost>> portfolio(String business, String? staff) =>
      KuaforumFeedRepository().fetchSalonFeed(business, staffId: staff);

  Future<List<_Row>> salons() async {
    final results = <_Row>[];
    while (true) {
      final page = await _db
          .from('businesses')
          .select(_columns)
          .eq('status', 'active')
          .order('name')
          .order('id')
          .range(results.length, results.length + 99);
      results.addAll(page.map(_adaptSalon));
      if (page.length < 100) return results;
    }
  }

  Future<Set<String>> favorites() async {
    final rows = await _db
        .from('salon_favorites')
        .select('business_id')
        .eq('user_id', _db.auth.currentUser!.id);
    return rows.map((r) => r['business_id'] as String).toSet();
  }

  Future<void> setFavorite(String business, bool enabled) async {
    final keys = {'user_id': _db.auth.currentUser!.id, 'business_id': business};
    final table = _db.from('salon_favorites');
    if (enabled) {
      await table.upsert(keys, ignoreDuplicates: true);
    } else {
      await table.delete().match(keys);
    }
  }

  Future<SalonInfo> details(String business) async {
    final params = {'p_business_id': business};
    final salon = await _db
        .from('businesses')
        .select(_columns)
        .eq('status', 'active')
        .eq('id', business)
        .single();
    final results = await Future.wait([
      _db.rpc('salon_staff', params: params),
      _db.rpc('salon_reviews', params: params),
    ]);
    return (
      salon: _adaptSalon(salon),
      staff: List<_Row>.from(results[0] as List),
      reviews: List<_Row>.from(results[1] as List),
    );
  }

  Future<List<DateTime>> slots(
    String business,
    String service,
    String staff,
    DateTime day,
  ) async {
    final result = await _db.rpc(
      'salon_slots',
      params: {
        'p_business_id': business,
        'p_service_id': service,
        'p_staff_id': staff,
        'p_day': _isoDay(day),
      },
    );
    return (result as List).cast<String>().map(DateTime.parse).toList();
  }

  Future<void> book(
    String business,
    String service,
    String staff,
    DateTime start,
    num price,
    int minutes,
    String name,
  ) async {
    await _db.rpc(
      'salon_book',
      params: {
        'p_business_id': business,
        'p_service_id': service,
        'p_staff_id': staff,
        'p_price': price,
        'p_minutes': minutes,
        'p_name': name,
        'p_start': start.toUtc().toIso8601String(),
      },
    );
  }
}

Widget _retry(String message, VoidCallback reload) => Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          TextButton.icon(
            onPressed: reload,
            icon: const Icon(Icons.refresh),
            label: const Text('Tekrar dene'),
          ),
        ],
      ),
    );
Widget _title(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );

class SalonSearch extends StatefulWidget {
  const SalonSearch({
    super.key,
    this.favoritesOnly = false,
    this.repository = const SalonRepository(),
  });
  final bool favoritesOnly;
  final SalonRepository repository;
  @override
  State<SalonSearch> createState() => _SalonSearchState();
}

class _SalonSearchState extends State<SalonSearch> {
  late Future<List<_Row>> _data = _load();
  Set<String> _favorites = {};
  final _saving = <String>{};
  final _search = TextEditingController();
  bool _openOnly = false;
  _Sort _sort = _Sort.name;
  Timer? _timer;

  void _tick() {
    final now = DateTime.now();
    _timer = Timer(
        Duration(milliseconds: 60000 - now.millisecondsSinceEpoch % 60000), () {
      if (_openOnly) {
        setState(() {});
        _tick();
      }
    });
  }

  void _clear() {
    _timer?.cancel();
    _search.clear();
    setState(() {
      _onlyFavorites = false;
      _openOnly = false;
      _budget = null;
      _sort = _Sort.name;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  late bool _onlyFavorites = widget.favoritesOnly;
  num? _budget;

  Future<List<_Row>> _load() async {
    final rows = await widget.repository.salons();
    _favorites = await widget.repository.favorites();
    return rows;
  }

  Future<void> _refresh() async {
    setState(() {
      _data = _load();
    });
    try {
      await _data;
    } catch (_) {
      /* FutureBuilder displays retry. */
    }
  }

  Future<void> _toggle(String id) async {
    final enable = !_favorites.contains(id);
    setState(() => _saving.add(id));
    try {
      await widget.repository.setFavorite(id, enable);
      if (enable) {
        _favorites.add(id);
      } else {
        _favorites.remove(id);
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Favoriler güncellenemedi.')),
        );
    } finally {
      if (mounted) setState(() => _saving.remove(id));
    }
  }

  Widget _card(_Row salon, List<_Row> services) {
    final id = salon['id'] as String;
    final closed = salon['is_temporarily_closed'] == true;
    final logo = salon['logo_url'] as String?;
    final liked = _favorites.contains(id);
    final name = salon['name'].toString().trim();
    final icon = ExcludeSemantics(
        child: Text(name.isEmpty ? '♡' : name.characters.first.toUpperCase(),
            style: const TextStyle(
                fontSize: 23, fontWeight: FontWeight.w600, color: _accent)));
    return Card(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xffebdade))),
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: _blush,
          child: logo == null || logo.isEmpty
              ? icon
              : ClipOval(
                  child: Image.network(
                    logo,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => icon,
                  ),
                ),
        ),
        title: Text(
          salon['name'],
          style: const TextStyle(
              fontWeight: FontWeight.w700, fontSize: 17, color: salonInk),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((salon['address'] ?? '').isNotEmpty)
              Text(salon['address'],
                  style:
                      const TextStyle(fontSize: 13, color: Color(0xff765963))),
            const SizedBox(height: 6),
            if (closed)
              const Text(
                'Geçici olarak kapalı',
                style: TextStyle(color: _accent),
              )
            else if (services.isNotEmpty)
              Text(
                '${services.length} hizmet • En düşük ${_price(services.first['price'])}',
                style: const TextStyle(
                    color: _accent, fontWeight: FontWeight.w600, fontSize: 13),
              )
            else
              const Text('Henüz hizmet eklenmedi'),
          ],
        ),
        trailing: IconButton(
          tooltip: liked ? 'Favorilerden çıkar' : 'Favorilere ekle',
          onPressed: _saving.contains(id) ? null : () => _toggle(id),
          icon: Icon(
            liked ? Icons.favorite : Icons.favorite_border,
            color: _accent,
          ),
        ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                SalonDetail(businessId: id, repository: widget.repository),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<_Row>>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError)
            return _retry('Salonlar yüklenemedi.', _refresh);
          final now = DateTime.now();
          final rows = <({_Row salon, List<_Row> services})>[];
          for (final salon in snapshot.requireData) {
            if (_onlyFavorites && !_favorites.contains(salon['id'])) continue;
            if (_openOnly && !salonOpenAt(salon, now)) continue;
            final services = _matchedServices(salon, _search.text, _budget);
            if (services != null) rows.add((salon: salon, services: services));
          }
          if (_sort != _Sort.name)
            rows.sort((a, b) {
              if (a.services.isEmpty != b.services.isEmpty)
                return a.services.isEmpty ? 1 : -1;
              if (a.services.isNotEmpty) {
                final c = (a.services.first['price'] as num)
                    .compareTo(b.services.first['price'] as num);
                if (c != 0) return _sort == _Sort.low ? c : -c;
              }
              return (a.salon['name'] as String).compareTo(b.salon['name']);
            });
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(16),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: rows.length + 1,
              itemBuilder: (context, index) {
                if (index > 0)
                  return _card(rows[index - 1].salon, rows[index - 1].services);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SalonHeading(
                        'Salonunu bul', Icons.content_cut_rounded),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Salon, semt veya hizmet ara',
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Aramayı temizle',
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(_search.clear)),
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilterChip(
                          label: const Text('Favorilerim'),
                          selected: _onlyFavorites,
                          onSelected: (v) => setState(() => _onlyFavorites = v),
                        ),
                        FilterChip(
                            label: const Text('Şu an açık'),
                            selected: _openOnly,
                            onSelected: (v) {
                              _timer?.cancel();
                              if (v) _tick();
                              setState(() => _openOnly = v);
                            }),
                        PopupMenuButton<_Sort>(
                            initialValue: _sort,
                            onSelected: (v) => setState(() => _sort = v),
                            itemBuilder: (_) => [
                                  for (final s in _Sort.values)
                                    PopupMenuItem(
                                        value: s, child: Text(s.label))
                                ],
                            child: Chip(
                                avatar: const Icon(Icons.sort, size: 18),
                                label: Text(_sort == _Sort.name
                                    ? 'Sırala'
                                    : _sort.label))),
                        PopupMenuButton<int>(
                          onSelected: (v) =>
                              setState(() => _budget = v == 0 ? null : v),
                          itemBuilder: (_) => [
                            for (final value in [0, 500, 1000, 2000, 5000])
                              PopupMenuItem(
                                value: value,
                                child: Text(
                                  value == 0
                                      ? 'Sınır yok'
                                      : 'En fazla ${_price(value)}',
                                ),
                              ),
                          ],
                          child: Chip(
                            avatar: const Icon(Icons.tune, size: 18),
                            label: Text(
                              _budget == null
                                  ? 'Bütçe'
                                  : 'En fazla ${_price(_budget!)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_search.text.isNotEmpty ||
                        _openOnly ||
                        _onlyFavorites ||
                        _budget != null ||
                        _sort != _Sort.name)
                      TextButton.icon(
                          onPressed: _clear,
                          icon: const Icon(Icons.clear_all),
                          label: const Text('Filtreleri temizle')),
                    if (rows.isNotEmpty)
                      _title('${rows.length} salon')
                    else
                      SalonEmpty('Eşleşen salon yok', Icons.search_off_rounded,
                          hint: _onlyFavorites
                              ? 'Favoriler filtresini kaldırarak diğer salonları görebilirsin.'
                              : 'Aramanı veya filtrelerini değiştirerek tekrar dene.'),
                  ],
                );
              },
            ),
          );
        },
      );
}

class SalonDetail extends StatefulWidget {
  const SalonDetail({
    super.key,
    required this.businessId,
    this.staffId,
    this.repository = const SalonRepository(),
  });
  final String businessId;
  final String? staffId;
  final SalonRepository repository;
  @override
  State<SalonDetail> createState() => _SalonDetailState();
}

class _SalonDetailState extends State<SalonDetail> {
  late Future<SalonInfo> _data = widget.repository.details(widget.businessId);
  Future<List<DateTime>>? _slots;
  _Row? _service;
  late String? _staffId = widget.staffId;
  late DateTime _today = _istanbul(DateTime.now());
  late DateTime _day = _today;
  bool _saving = false;

  void _reload() {
    setState(() {
      _today = _istanbul(DateTime.now());
      _day = _today;
      _service = null;
      _slots = null;
      _data = widget.repository.details(widget.businessId);
    });
  }

  bool _eligible(_Row person) {
    final ids = _service?['staff_ids'] as List?;
    return ids == null || ids.contains(person['id']);
  }

  void _update(
    List<_Row> staff, {
    _Row? service,
    String? staffId,
    DateTime? day,
  }) {
    setState(() {
      _service = service ?? _service;
      _staffId = staffId ?? _staffId;
      _day = day ?? _day;
      if (!staff.where(_eligible).any((row) => row['id'] == _staffId))
        _staffId = null;
      _slots = _service == null || _staffId == null
          ? null
          : widget.repository.slots(
              widget.businessId,
              _service!['id'],
              _staffId!,
              _day,
            );
    });
  }

  Future<void> _confirm(SalonInfo info, DateTime start) async {
    final service = _service!;
    final staff = info.staff.firstWhere((row) => row['id'] == _staffId);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Randevu bilgileri'),
        content: Text(
          "${info.salon['name']}\n${service['name']} • ${staff['name']}\n${_date(_day)} · ${salonSlotLabel(start)} (TSİ)\n${service['minutes']} dk • ${_price(service['price'])}\n\nRandevu durumunu Randevular bölümünde görebilirsin.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Talep gönder'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.repository.book(
        widget.businessId,
        service['id'],
        staff['id'],
        start,
        service['price'],
        service['minutes'],
        service['name'],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Randevu kaydedildi. Durumunu Randevular bölümünden kontrol et.'),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (e is PostgrestException && e.code == 'P0101') {
        _reload();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Hizmet bilgileri değişti. Güncel fiyatı ve süreyi inceleyip tekrar seç.')));
        return;
      }
      _update(info.staff);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Talep doğrulanamadı. Randevularını ve güncel saatleri kontrol et.',
          ),
        ),
      );
    }
  }

  Widget _schedule(SalonInfo info) {
    final hours = List<_Row>.from(info.salon['salon_hours'] as List)
      ..sort((a, b) => (a['weekday'] as int).compareTo(b['weekday'] as int));
    String time(int t) =>
        "${(t ~/ 60).toString().padLeft(2, '0')}:${(t % 60).toString().padLeft(2, '0')}";
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Çalışma saatleri'),
      children: [
        if (hours.isEmpty) const Text('Henüz çalışma saati eklenmedi.'),
        for (final row in hours)
          ListTile(
            dense: true,
            title: Text(_weekdays[(row['weekday'] as int) - 1]),
            trailing: Text("${time(row['opens'])} – ${time(row['closes'])}"),
          ),
      ],
    );
  }

  Widget _dates(SalonInfo info) => SizedBox(
        height: 38 + MediaQuery.textScalerOf(context).scale(44),
        child: ListView.separated(
          key: ValueKey(_isoDay(_today)),
          scrollDirection: Axis.horizontal,
          itemCount: 91,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, index) {
            final date = _today.add(Duration(days: index));
            final selected = _isoDay(date) == _isoDay(_day);
            return Material(
              color: selected ? _accent : Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _update(info.staff, day: date),
                child: Semantics(
                  selected: selected,
                  label: '${_date(date)} ${date.year}',
                  excludeSemantics: true,
                  button: true,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Text(
                        "${index == 0 ? 'Bugün' : _weekdays[date.weekday - 1]}\n${date.day} ${_months[date.month - 1]}",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: selected ? Colors.white : _accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );

  Widget _available(SalonInfo info) => FutureBuilder<List<DateTime>>(
        future: _slots,
        builder: (_, snapshot) {
          if (snapshot.connectionState != ConnectionState.done || _saving)
            return const LinearProgressIndicator();
          if (snapshot.hasError)
            return _retry('Saatler alınamadı.', () => _update(info.staff));
          if (snapshot.requireData.isEmpty)
            return const Text(
              'Bu gün için uygun saat yok. Başka bir gün seçebilirsin.',
            );
          return Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final start in snapshot.requireData)
                OutlinedButton(
                  onPressed: () => _confirm(info, start),
                  child: Text(salonSlotLabel(start)),
                ),
            ],
          );
        },
      );

  List<Widget> _booking(SalonInfo info) {
    final services = _services(info.salon);
    if (info.salon['is_temporarily_closed'] == true)
      return [const Text('Salon geçici olarak kapalı.')];
    if (services.isEmpty || info.staff.isEmpty)
      return [const Text('Bu salon henüz randevu almıyor.')];
    return [
      _title('Hizmet seç'),
      for (final s in services)
        Card(
          elevation: 0,
          color: s == _service ? _blush : Colors.white,
          child: ListTile(
            onTap: () => _update(info.staff, service: s),
            selected: s == _service,
            title: Text(s['name'],
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Wrap(spacing: 12, children: [
              Text("${s['minutes']} dk"),
              Text(_price(s['price']),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: salonWine)),
            ]),
            leading: Icon(
              s == _service ? Icons.check_circle : Icons.radio_button_off,
            ),
          ),
        ),
      _title('Uzman seç'),
      Wrap(
        spacing: 6,
        children: [
          for (final person in info.staff.where(_eligible))
            ChoiceChip(
              label: Text(person['name']),
              selected: person['id'] == _staffId,
              onSelected: (_) => _update(info.staff, staffId: person['id']),
            ),
        ],
      ),
      if (info.staff.where(_eligible).isEmpty)
        const Text('Bu hizmet için şu an uygun uzman yok.'),
      if (widget.staffId != null &&
          !info.staff.any((p) => p['id'] == widget.staffId))
        const Text('Paylaşımı yapan uzman bu salonda randevu almıyor.'),
      if (_slots != null) ...[
        _title('Gün seç'),
        _dates(info),
        _title('Uygun saatler (TSİ)'),
        _available(info),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Salon ve randevu'),
          actions: [
            IconButton(
              onPressed: _saving ? null : _reload,
              icon: const Icon(Icons.refresh),
              tooltip: 'Yenile',
            ),
          ],
        ),
        body: FutureBuilder<SalonInfo>(
          future: _data,
          builder: (_, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError)
              return _retry('Salon bilgilerine erişilemiyor.', _reload);
            final info = snapshot.requireData;
            final reviews = info.reviews;
            final average = reviews.isEmpty
                ? null
                : reviews.fold<num>(0, (n, r) => n + (r['rating'] as num)) /
                    reviews.length;
            return AbsorbPointer(
              absorbing: _saving,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                children: [
                  Container(
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xff50192e), Color(0xff912e49)])),
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                                header: true,
                                child: Text(info.salon['name'],
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 23,
                                        letterSpacing: -.5))),
                            if (info.salon['address'] != null)
                              Text(info.salon['address'],
                                  style: const TextStyle(
                                      color: Color(0xffffe8ed))),
                            if (average != null)
                              Text(
                                  '★ ${average.toStringAsFixed(1)} • ${reviews.length} değerlendirme',
                                  style: const TextStyle(
                                      color: Color(0xffffe3b3),
                                      fontWeight: FontWeight.w600)),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: salonWine),
                                icon: const Icon(Icons.collections_outlined,
                                    size: 19),
                                label: const Text('Portfolyoyu incele'),
                                onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                        builder: (_) => _Portfolio(
                                            repository: widget.repository,
                                            businessId: widget.businessId,
                                            staff: info.staff,
                                            initialId: _staffId)))),
                          ])),
                  _schedule(info),
                  ..._booking(info),
                  _title('Müşteri yorumları'),
                  if (reviews.isEmpty) const Text('Henüz değerlendirme yok.'),
                  for (final r in reviews)
                    Card(
                      color: Colors.white,
                      elevation: 0,
                      child: ListTile(
                        title:
                            Text("${r['service_name']} • ${r['staff_name']}"),
                        subtitle: Text(r['comment'] ?? ''),
                        trailing: Text("★ ${r['rating']}"),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      );
}

class _Portfolio extends StatefulWidget {
  const _Portfolio(
      {required this.repository,
      required this.businessId,
      required this.staff,
      required this.initialId});
  final SalonRepository repository;
  final String businessId;
  final List<_Row> staff;
  final String? initialId;

  @override
  State<_Portfolio> createState() => _PortfolioState();
}

class _PortfolioState extends State<_Portfolio> {
  late String? _selected = widget.staff.any((p) => p['id'] == widget.initialId)
      ? widget.initialId
      : null;
  late Future<List<KuaforumFeedPost>> _posts =
      widget.repository.portfolio(widget.businessId, _selected);

  void _select(String? id) {
    setState(() {
      _selected = id;
      _posts = widget.repository.portfolio(widget.businessId, id);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Son çalışmalar')),
      body: Column(children: [
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              ChoiceChip(
                  label: const Text('Tüm salon'),
                  selected: _selected == null,
                  onSelected: (_) => _select(null)),
              for (final person in widget.staff)
                Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                        label: Text(person['name']),
                        selected: _selected == person['id'],
                        onSelected: (_) => _select(person['id'])))
            ])),
        Expanded(
            child: FutureBuilder<List<KuaforumFeedPost>>(
                future: _posts,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done)
                    return const Center(child: CircularProgressIndicator());
                  if (snapshot.hasError)
                    return _retry(
                        'Çalışmalar yüklenemedi.', () => _select(_selected));
                  final posts = snapshot.requireData;
                  if (posts.isEmpty)
                    return const Center(child: Text('Henüz paylaşım yok.'));
                  return ListView.builder(
                      key: ValueKey(_selected),
                      padding: const EdgeInsets.all(12),
                      itemCount: posts.length,
                      itemBuilder: (_, index) {
                        final post = posts[index];
                        return Card(
                            key: ValueKey(post.id),
                            clipBehavior: Clip.antiAlias,
                            color: Colors.white,
                            child: Column(children: [
                              if (post.isVideo)
                                InlineFeedVideo(url: post.mediaUrl)
                              else
                                Image.network(post.mediaUrl,
                                    width: double.infinity,
                                    height: 285,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) =>
                                        const SizedBox(
                                            height: 100,
                                            child: Center(
                                                child: Text(
                                                    'Görsel yüklenemedi.')))),
                              ListTile(
                                  title: Text(post.authorName),
                                  subtitle: Text(post.caption))
                            ]));
                      });
                })),
      ]));
}
