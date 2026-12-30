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
                              suffixIcon: search.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Aramayı temizle',
                                      icon: const Icon(Icons.clear),
                                      onPressed: () =>
                                          setState(search.clear)))),
                      const SizedBox(height: 8),
                      _FeedTabs(
                          value: videos,
                          onChanged: (v) => setState(() => videos = v)),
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
                  const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                          'Paylaşımlar yüklenemedi. Bağlantını kontrol et.',
                          textAlign: TextAlign.center)),
                  OutlinedButton.icon(
                      onPressed: () => fetch(refresh: retryRefresh),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Yeniden dene'))
                ] else ...[
                  if (posts.isEmpty)
                    SalonEmpty(
                        widget.following
                            ? 'Takip akışın henüz boş.'
                            : 'Henüz paylaşım yok.',
                        widget.following
                            ? Icons.favorite_outline_rounded
                            : Icons.collections_outlined,
                        hint: widget.following
                            ? 'Takip ettiğin salon ve uzmanların paylaşımlarını burada göreceksin.'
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

class _FeedTabs extends StatelessWidget {
  const _FeedTabs({required this.value, required this.onChanged});
  final bool? value;
  final ValueChanged<bool?> onChanged;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final showIcons = box.maxWidth > 350 &&
            MediaQuery.textScalerOf(context).scale(12) <= 13;
        return DecoratedBox(
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: const Color(0xfff2e9e6)),
            child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(children: [
                  for (final entry in <(bool?, String, IconData)>[
                    (null, 'Tümü', Icons.grid_view_rounded),
                    (false, 'Fotoğraf', Icons.photo_outlined),
                    (true, 'Video', Icons.play_circle_outline_rounded)
                  ])
                    Expanded(
                        flex: entry.$1 == false ? 5 : 4,
                        child: Semantics(
                            button: true,
                            selected: value == entry.$1,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOut,
                              decoration: BoxDecoration(
                                  color: value == entry.$1
                                      ? Colors.white
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: value == entry.$1
                                      ? const [
                                          BoxShadow(
                                              color: Color(0x10000000),
                                              offset: Offset(0, 2),
                                              blurRadius: 6)
                                        ]
                                      : null),
                              child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () => onChanged(entry.$1),
                                    child: Container(
                                      constraints:
                                          const BoxConstraints(minHeight: 44),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 3, vertical: 8),
                                      child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (showIcons) ...[
                                              Icon(entry.$3,
                                                  size: 16,
                                                  color: entry.$1 == value
                                                      ? salonWine
                                                      : salonInk),
                                              const SizedBox(width: 5)
                                            ],
                                            Flexible(
                                                child: Text(entry.$2,
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                        fontWeight: value ==
                                                                entry.$1
                                                            ? FontWeight.w800
                                                            : FontWeight.w500,
                                                        fontSize: 13,
                                                        color: value == entry.$1
                                                            ? salonWine
                                                            : salonInk))),
                                          ]),
                                    ),
                                  )),
                            ))),
                ])));
      });
}
