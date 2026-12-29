import 'salon_reports.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'agenda.dart';
import 'customer.dart';

Future<void> openSection(BuildContext c, String title, Widget body) =>
    Navigator.push(
        c,
        MaterialPageRoute<void>(
            builder: (_) =>
                Scaffold(appBar: AppBar(title: Text(title)), body: body)));

Future<String?> ask(BuildContext context, String label,
    {String initial = '', int max = 80, int min = 2}) async {
  String text = initial;
  return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
          builder: (c, change) => AlertDialog(
                  title: Text(label),
                  content: SingleChildScrollView(
                      child: TextFormField(
                          autofocus: true,
                          initialValue: initial,
                          maxLength: max,
                          maxLines: null,
                          onChanged: (v) => change(() => text = v.trim()))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Vazgeç')),
                    FilledButton(
                        onPressed: text.length < min
                            ? null
                            : () => Navigator.pop(c, text),
                        child: const Text('Devam'))
                  ])));
}

Future<void> reportPost(BuildContext c, String id) async {
  final reason = await ask(c, 'Bildiriminin nedeni', max: 500, min: 3);
  if (reason != null && c.mounted)
    await perform(
        c,
        () =>
            db.from('salon_reports').insert({'post_id': id, 'reason': reason}),
        () async {});
}

class SalonAccount extends StatelessWidget {
  final bool owner, employee;
  final VoidCallback? joined;
  const SalonAccount(
      {super.key, this.owner = false, this.employee = false, this.joined});
  Future<List<RowData>> load() async {
    final profile =
        await db.from('profiles').select('full_name').eq('id', uid).single();
    if (!owner) return [profile];
    final salons = await db
        .from('businesses')
        .select('id,name,address,status')
        .eq('owner_id', uid);
    if (salons.isEmpty) {
      profile['applications'] = await db
          .from('salon_applications')
          .select()
          .eq('owner_id', uid)
          .order('created_at')
          .limit(1);
    }
    return [profile, ...salons];
  }

  Future<void> apply(BuildContext c, Future<void> Function() refresh) async {
    final name = await ask(c, 'Salonun adı', max: 100);
    if (name == null || !c.mounted) return;
    final address = await ask(c, 'İl, ilçe ve açık adres', min: 5, max: 250);
    if (address == null || !c.mounted) return;
    await perform(
        c,
        () => db
            .from('salon_applications')
            .insert({'name': name, 'address': address}),
        refresh);
  }

  Future<void> invite(BuildContext c, String id) async {
    await perform(c, () async {
      final token = await db.rpc('salon_invite', params: {'p_business_id': id});
      if (!c.mounted) return;
      await showDialog<void>(
          context: c,
          builder: (d) => AlertDialog(
                  title: const Text('Çalışan daveti'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        '24 saat geçerli bu tek kullanımlık kodu yalnızca davet ettiğin çalışanla paylaş.'),
                    SelectableText(token)
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d),
                        child: const Text('Kapat')),
                    FilledButton(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: token));
                          if (d.mounted) Navigator.pop(d);
                        },
                        child: const Text('Kopyala'))
                  ]));
    }, () async {});
  }

  Future<void> join(BuildContext c) async {
    final code = await ask(c, 'Çalışan davet kodu', min: 36, max: 36);
    if (code == null || !c.mounted) return;
    try {
      Future<dynamic> submit(bool accept) async => await db
          .rpc('salon_join', params: {'p_token': code, 'p_accept': accept});
      final name = await submit(false);
      if (!c.mounted ||
          !await confirm(
              c, '$name ekibine çalışan olarak katılmak istiyor musun?'))
        return;
      await submit(true);
      if (c.mounted) joined?.call();
    } catch (_) {
      if (c.mounted)
        ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
            content: Text(
                'Davet doğrulanamadı. Kodu ve geçerlilik süresini kontrol et.')));
    }
  }

  @override
  Widget build(BuildContext context) => DataList(
      load: load,
      content: (c, data, refresh) {
        final name = data.first['full_name'] as String? ?? '';
        final apps = rows(data.first['applications'] ?? []);
        final pending = apps.isNotEmpty && apps.first['status'] == 'pending';
        return [
          ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(name.isEmpty ? 'Adını ekle' : name),
              subtitle: Text(owner
                  ? 'İşletme sahibi'
                  : employee
                      ? 'Çalışan'
                      : 'Müşteri'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () async {
                final value = await ask(c, 'Ad soyad', initial: name);
                if (value != null && c.mounted)
                  await perform(
                      c,
                      () => db.rpc('salon_profile', params: {'p_name': value}),
                      refresh);
              }),
          const Divider(),
          if (!owner && !employee) ...[
            ListTile(
                leading: const Icon(Icons.favorite_outline),
                title: const Text('Favori salonlarım'),
                onTap: () => openSection(
                    c, 'Favoriler', const SalonSearch(favoritesOnly: true))),
            ListTile(
                leading: const Icon(Icons.group_add_outlined),
                title: const Text('Çalışan davetini kabul et'),
                onTap: () => join(c)),
          ],
          if (owner && data.length > 1)
            ListTile(
                leading: const Icon(Icons.insights),
                title: const Text('Raporlar ve müşteriler'),
                onTap: () =>
                    openSection(c, 'Salon raporları', const SalonReports())),
          if (owner && data.length == 1) ...[
            if (apps.isNotEmpty)
              Text(
                  "${apps.first['name']} • ${pending ? 'Başvurun onay bekliyor' : 'Başvurun reddedildi'}"),
            if (!pending)
              FilledButton(
                  onPressed: () => apply(c, refresh),
                  child: const Text('Salon başvurusu oluştur'))
          ],
          for (final b in data.skip(1))
            Card(
                child: Column(children: [
              ListTile(
                  title: Text(b['name']), subtitle: Text(b['address'] ?? '')),
              if (b['status'] == 'active')
                ListTile(
                    leading: const Icon(Icons.group_add_outlined),
                    title: const Text('Çalışan davet et'),
                    onTap: () => invite(c, b['id']))
              else
                const Text('İşletme aktif değil')
            ])),
          ListTile(
              leading: const Icon(Icons.calendar_month),
              title: const Text('Randevularım'),
              onTap: () => openSection(c, 'Takvim', Agenda(owner: owner))),
          ListTile(
              leading: const Icon(Icons.notifications_none),
              title: const Text('Bildirimler'),
              onTap: () => openSection(c, 'Bildirimler', const Notices())),
        ];
      });
}

class AdminList extends StatelessWidget {
  final int section;
  const AdminList(this.section, {super.key});
  Future<List<RowData>> load() async {
    if (section == 0)
      return await db
          .from('salon_applications')
          .select()
          .eq('status', 'pending')
          .order('created_at');
    if (section == 1) {
      final hidden = await db.from('salon_discover_hidden').select();
      final salons = await db
          .from('businesses')
          .select('id,name,address')
          .eq('status', 'active')
          .order('name');
      return [
        for (final s in salons)
          {...s, 'hidden': hidden.any((v) => v['business_id'] == s['id'])}
      ];
    }
    return await db
        .from('salon_reports')
        .select('*,feed_posts(caption)')
        .eq('status', 'pending');
  }

  @override
  Widget build(BuildContext context) => DataList(
      load: load,
      content: (c, data, refresh) => [
            Text(
                [
                  'Bekleyen başvurular',
                  'Keşfet görünürlüğü',
                  'İçerik bildirimleri'
                ][section],
                style: Theme.of(c).textTheme.headlineSmall),
            if (data.isEmpty) const Text('Listelenecek kayıt yok.'),
            for (final a in data)
              if (section == 1)
                SwitchListTile(
                    title: Text(a['name']),
                    subtitle: Text(a['address'] ?? ''),
                    value: !a['hidden'],
                    onChanged: (v) => perform(c, () async {
                          final t = db.from('salon_discover_hidden');
                          if (v) {
                            await t.delete().eq('business_id', a['id']);
                          } else {
                            await t.insert({'business_id': a['id']});
                          }
                        }, refresh))
              else
                Card(
                    child: Column(children: [
                  ListTile(
                      title: Text(section == 0 ? a['name'] : a['reason']),
                      subtitle: Text(section == 0
                          ? a['address']
                          : a['feed_posts']?['caption'] ??
                              'İçerik görünmüyor')),
                  Wrap(children: [
                    for (final accept in [false, true])
                      TextButton(
                          onPressed: () async {
                            if (!await confirm(
                                    c, 'Bu kararı kaydetmek istiyor musun?') ||
                                !c.mounted) return;
                            await perform(c, () async {
                              if (section == 0) {
                                await db.rpc('salon_decide', params: {
                                  'p_id': a['id'],
                                  'p_accept': accept
                                });
                              } else {
                                await db
                                    .from('salon_reports')
                                    .update({
                                      'status': accept ? 'hidden' : 'dismissed'
                                    })
                                    .eq('id', a['id'])
                                    .eq('status', 'pending')
                                    .select()
                                    .single();
                              }
                            }, refresh);
                          },
                          child: Text(section == 0
                              ? (accept ? 'Onayla' : 'Reddet')
                              : (accept
                                  ? 'Gönderiyi gizle'
                                  : 'Bildirimi reddet')))
                  ])
                ]))
          ]);
}
