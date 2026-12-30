import 'package:flutter/material.dart';
import 'salon_theme.dart';

DateTime? _local(Object? value) =>
    DateTime.tryParse(value?.toString() ?? '')?.toLocal();

String _two(int n) => n.toString().padLeft(2, '0');

String messageTime(Object? value, {DateTime? now, bool clockOnly = false}) {
  final time = _local(value);
  if (time == null) return '';
  final today = now ?? DateTime.now();
  if (clockOnly || DateUtils.isSameDay(today, time)) {
    return '${_two(time.hour)}:${_two(time.minute)}';
  }
  return messageDay(value, now: today);
}

String messageDay(Object? value, {DateTime? now}) {
  final time = _local(value);
  if (time == null) return '';
  final today = now ?? DateTime.now();
  if (DateUtils.isSameDay(today, time)) return 'Bugün';
  if (DateUtils.isSameDay(
      DateTime(today.year, today.month, today.day - 1), time)) {
    return 'Dün';
  }
  return '${_two(time.day)}.${_two(time.month)}.${time.year}';
}

class ChatBubble extends StatelessWidget {
  final bool mine;
  final String text;
  final Object? timestamp;
  final bool showDay;
  const ChatBubble(
      {super.key,
      required this.mine,
      required this.text,
      required this.timestamp,
      required this.showDay});
  @override
  Widget build(BuildContext context) {
    final day = messageDay(timestamp);
    return Column(children: [
      if (showDay && day.isNotEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(children: [
              const Expanded(child: Divider()),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(day,
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(color: salonWine))),
              const Expanded(child: Divider())
            ])),
      Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints:
              BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 7),
          decoration: BoxDecoration(
            color: Colors.white,
            gradient: mine
                ? const LinearGradient(
                    colors: [Color(0xff802b48), salonWine],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight)
                : null,
            boxShadow: const [
              BoxShadow(
                  color: Color(0x0A330F20),
                  blurRadius: 10,
                  offset: Offset(0, 3))
            ],
            borderRadius: BorderRadius.circular(18).copyWith(
              bottomRight: mine ? const Radius.circular(4) : null,
              bottomLeft: mine ? null : const Radius.circular(4),
            ),
            border: mine ? null : Border.all(color: salonRose),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            SelectableText(text,
                style: TextStyle(
                    color: mine ? Colors.white : salonInk, height: 1.35)),
            const SizedBox(height: 3),
            Text(messageTime(timestamp, clockOnly: true),
                style: TextStyle(
                    fontSize: 11,
                    color: mine ? Colors.white70 : const Color(0xff705663))),
          ]),
        ),
      ),
    ]);
  }
}
