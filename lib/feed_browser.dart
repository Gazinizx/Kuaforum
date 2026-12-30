import 'salon_theme.dart';
import 'customer.dart' show SalonSearch;
import 'package:flutter/material.dart';
import 'data/kuaforum_feed_repository.dart';

String _normalize(String text) => text
    .replaceAll('İ', 'i')
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ş', 's')
    .replaceAll('ğ', 'g')
    .replaceAll('ç', 'c');

class FeedBrowser extends StatefulWidget {
  const FeedBrowser(
      {super.key,
      required this.following,
      required this.load,
      required this.card});
  final bool following;
  final Future<List<KuaforumFeedPost>> Function(int offset, int limit) load;
  final Widget Function(KuaforumFeedPost post) card;
  @override
  State<FeedBrowser> createState() => _FeedBrowserState();
}

class _FeedBrowserState extends State<FeedBrowser> {
  static const pageSize = 12;
  final search = TextEditingController();
  final posts = <String, KuaforumFeedPost>{};
  int offset = 0;
  int revision = 0;
  bool busy = false, more = true, failed = false, retryRefresh = false;
  bool? videos;

  @override
  void initState() {
    super.initState();
    fetch(refresh: true);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> fetch({bool refresh = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final page = await widget.load(refresh ? 0 : offset, pageSize);
      if (!mounted) return;
      setState(() {
        if (refresh) {
          revision++;
          offset = 0;
          posts.clear();
        }
        for (final post in page) {
          posts.putIfAbsent(post.id, () => post);
        }
        offset += page.length;
        more = page.length == pageSize;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          failed = true;
          retryRefresh = refresh;
        });
    } finally {
      if (mounted)
        setState(() {
          busy = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final terms = _normalize(search.text).trim().split(RegExp(r'\s+'));
    final results = posts.values.where((p) {
      if (videos != null && videos != p.isVideo) return false;
      final text = _normalize('${p.authorName} ${p.businessName} ${p.caption}');
      return terms.every(text.contains);
    }).toList();
    return RefreshIndicator(
        onRefresh: () => fetch(refresh: true),
        child: ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 26),
            itemCount: results.length + 2,
            itemBuilder: (c, i) {
              if (i == 0)
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SalonHeading(
                          widget.following ? 'Takip ettiklerin' : 'Keşfet',
                          widget.following
                              ? Icons.favorite_border_rounded
                              : Icons.auto_awesome_outlined),
                      const SizedBox(height: 14),
                      TextField(
                          controller: search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                              hintText: 'Salon, uzman veya işlem',
                              prefixIcon: const Icon(Icons.search),
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18)),
                              suffixIcon: search.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Aramayı temizle',
                                      icon: const Icon(Icons.clear),
                                      onPressed: () =>
                                          setState(search.clear)))),
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, children: [
                        for (final f in <bool?, String>{
                          null: 'Tümü',
                          false: 'Fotoğraf',
                          true: 'Video'
                        }.entries)
                          ChoiceChip(
                              label: Text(f.value),
                              selected: videos == f.key,
                              showCheckmark: false,
                              onSelected: (_) => setState(() => videos = f.key))
                      ]),
                      const SizedBox(height: 12),
                    ]);
              if (i <= results.length) {
                final post = results[i - 1];
                return KeyedSubtree(
                    key: ValueKey((revision, post.id)),
                    child: widget.card(post));
              }
              return Column(children: [
                if (busy)
                  const Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator())
                else if (failed) ...[
                  const Text('Paylaşımlar yüklenemedi. Bağlantını kontrol et.'),
                  OutlinedButton.icon(
                      onPressed: () => fetch(refresh: retryRefresh),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Yeniden dene'))
                ] else ...[
                  if (posts.isEmpty)
                    SalonEmpty(
                        widget.following
                            ? 'Takip ettiğin salon ve uzmanların paylaşımları burada görünecek.'
                            : 'Henüz paylaşım yok.',
                        Icons.collections_outlined,
                        hint: widget.following
                            ? 'Keşfet’ten yeni salonlar bulabilirsin.'
                            : 'Salonların hizmetlerini ve uygun saatlerini inceleyebilirsin.'),
                  if (posts.isEmpty)
                    FilledButton.icon(
                        icon: const Icon(Icons.storefront_outlined),
                        label: const Text('Salonlara göz at'),
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => Theme(
                                    data: salonTheme(),
                                    child: Scaffold(
                                        appBar: AppBar(
                                            title: const Text('Salonlar')),
                                        body: const SalonSearch())))))
                  else if (results.isEmpty) ...[
                    SalonEmpty(
                        more
                            ? 'Yüklenen gönderilerde eşleşme yok.'
                            : 'Eşleşen gönderi bulunamadı.',
                        Icons.search_off_rounded),
                    TextButton.icon(
                        icon: const Icon(Icons.clear_all),
                        label: const Text('Filtreleri temizle'),
                        onPressed: () => setState(() {
                              search.clear();
                              videos = null;
                            })),
                  ],
                  if (more)
                    OutlinedButton.icon(
                        onPressed: () => fetch(),
                        icon: const Icon(Icons.expand_more),
                        label: const Text('Daha fazla göster'))
                ]
              ]);
            }));
  }
}
