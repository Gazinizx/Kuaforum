import 'package:flutter/material.dart';

const salonWine = Color(0xFF70213B);
const salonInk = Color(0xFF2E1E24);
const salonRose = Color(0xFFF6E6E8);
const _cream = Color(0xFFFBF8F5);
const _line = Color(0xFFE9DFDA);

ThemeData salonTheme() {
  final colors = ColorScheme.fromSeed(seedColor: salonWine).copyWith(
    primary: salonWine,
    onPrimary: Colors.white,
    primaryContainer: salonRose,
    onPrimaryContainer: salonWine,
    secondaryContainer: salonRose,
    onSecondaryContainer: salonWine,
    surface: Colors.white,
    onSurface: salonInk,
    onSurfaceVariant: const Color(0xFF735A62),
    outlineVariant: _line,
  );
  final base = ThemeData(
      useMaterial3: true,
      fontFamily: 'Manrope',
      colorScheme: colors,
      scaffoldBackgroundColor: _cream);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(26));
  const display = TextStyle(
      fontFamily: 'Bodoni',
      fontWeight: FontWeight.w600,
      fontSize: 29,
      letterSpacing: -.85,
      height: 1.14,
      color: salonInk);
  final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: _line));
  return base.copyWith(
    scaffoldBackgroundColor: _cream,
    appBarTheme: const AppBarTheme(
        backgroundColor: _cream,
        foregroundColor: salonWine,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 18,
        actionsIconTheme: IconThemeData(size: 22, color: salonWine),
        titleTextStyle: TextStyle(
            fontFamily: 'Bodoni',
            color: salonInk,
            fontWeight: FontWeight.w600,
            fontSize: 22,
            letterSpacing: -.45)),
    textTheme: base.textTheme.copyWith(
        headlineSmall: display,
        headlineMedium: display.copyWith(fontSize: 33),
        titleLarge: display.copyWith(fontSize: 23),
        titleMedium: base.textTheme.titleMedium!.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: salonInk,
            letterSpacing: -.32),
        bodyMedium: base.textTheme.bodyMedium!
            .copyWith(height: 1.43, letterSpacing: 0, color: salonInk),
        bodyLarge: base.textTheme.bodyLarge!
            .copyWith(height: 1.36, letterSpacing: 0, color: salonInk)),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            textStyle: const TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                fontSize: 14))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            minimumSize: const Size(44, 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            side: const BorderSide(color: Color(0xffd7bdc1)),
            textStyle: const TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                fontSize: 14))),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            textStyle: const TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                fontSize: 14))),
    dialogTheme: DialogThemeData(
        shape: shape,
        elevation: 0,
        backgroundColor: _cream,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
        titleTextStyle: display.copyWith(fontSize: 24),
        iconColor: salonWine,
        contentTextStyle:
            base.textTheme.bodyMedium?.copyWith(color: salonInk, height: 1.5),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16)),
    datePickerTheme: DatePickerThemeData(
        backgroundColor: _cream,
        shape: shape,
        headerBackgroundColor: salonWine,
        headerForegroundColor: Colors.white,
        headerHeadlineStyle:
            display.copyWith(color: Colors.white, fontSize: 26)),
    timePickerTheme: TimePickerThemeData(
        backgroundColor: _cream,
        shape: shape,
        dialBackgroundColor: salonRose,
        dialHandColor: salonWine),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: _cream,
        modalBackgroundColor: _cream,
        modalBarrierColor: Color(0x80200e15),
        dragHandleColor: Color(0xffd6bfc4),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
    popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        elevation: 6,
        shadowColor: const Color(0x35221018),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: _line))),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: salonWine, linearTrackColor: salonRose),
    listTileTheme: const ListTileThemeData(
        iconColor: salonWine,
        subtitleTextStyle: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 13,
            height: 1.45,
            color: Color(0xff705962))),
    expansionTileTheme: const ExpansionTileThemeData(
        iconColor: salonWine,
        collapsedIconColor: salonWine,
        shape: Border(),
        collapsedShape: Border()),
    tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
            color: salonInk, borderRadius: BorderRadius.circular(10))),
    textSelectionTheme: const TextSelectionThemeData(
        cursorColor: salonWine,
        selectionHandleColor: salonWine,
        selectionColor: Color(0x38B53D58)),
    cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: _line))),
    chipTheme: base.chipTheme.copyWith(
        backgroundColor: Colors.white,
        selectedColor: salonRose,
        checkmarkColor: salonWine,
        side: const BorderSide(color: _line),
        shape: const StadiumBorder(),
        labelStyle: const TextStyle(
            fontFamily: "Manrope",
            fontSize: 13,
            color: salonInk,
            fontWeight: FontWeight.w600)),
    inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: Colors.white,
        prefixIconColor: salonWine,
        contentPadding:
            const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
            borderSide: const BorderSide(color: salonWine, width: 1.6))),
    navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: salonRose,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontFamily: 'Manrope',
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.bold
                : FontWeight.w500,
            color:
                states.contains(WidgetState.selected) ? salonWine : salonInk))),
    dividerTheme: const DividerThemeData(color: _line, thickness: 1),
    snackBarTheme: const SnackBarThemeData(
        backgroundColor: salonInk,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16))),
        contentTextStyle: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.white)),
  );
}

class SalonHeading extends StatelessWidget {
  const SalonHeading(this.title, this.icon, {super.key});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Semantics(
      header: true,
      child: Row(children: [
        Expanded(
            child: Text(title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontFamily: 'Bodoni',
                    fontSize: 30,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.75,
                    color: salonInk))),
        const SizedBox(width: 10),
        SalonEmblem(icon, size: 42),
      ]));
}

class SalonEmpty extends StatelessWidget {
  const SalonEmpty(this.message, this.icon, {super.key, this.hint});
  final String message;
  final IconData icon;
  final String? hint;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        SalonEmblem(icon, size: 70),
        const SizedBox(height: 12),
        Text(message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium),
        if (hint != null) ...[
          const SizedBox(height: 6),
          Text(hint!,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]
      ])));
}

class SalonCover extends StatelessWidget {
  const SalonCover({super.key, required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final height = (c.maxWidth / 2.58).clamp(120.0, 210.0);
        return Semantics(
            header: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(23),
              child: SizedBox(
                  height: height,
                  width: double.infinity,
                  child: Stack(fit: StackFit.expand, children: [
                    const ColoredBox(color: Color(0xff32040e)),
                    Image.asset('assets/editorial.png',
                        fit: BoxFit.cover,
                        alignment: const Alignment(.35, -.34),
                        excludeFromSemantics: true,
                        filterQuality: FilterQuality.medium),
                    Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 21),
                          child: SizedBox(
                            width: c.maxWidth * .46,
                            height: height * .80,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.auto_awesome_rounded,
                                              color: Color(0xfff4d2ae),
                                              size: 15),
                                          SizedBox(width: 8),
                                          SizedBox(
                                              width: 44,
                                              child: Divider(
                                                  thickness: 1,
                                                  color: Color(0xffe7bd9e))),
                                        ]),
                                    const SizedBox(height: 8),
                                    Text(title.replaceFirst(' ', '\n'),
                                        semanticsLabel: title,
                                        style: const TextStyle(
                                            fontFamily: 'Bodoni',
                                            color: Color(0xfffffaf4),
                                            fontWeight: FontWeight.w600,
                                            fontSize: 36,
                                            letterSpacing: -1,
                                            height: 1.01)),
                                  ]),
                            ),
                          ),
                        )),
                  ])),
            ));
      });
}

class SalonEmblem extends StatelessWidget {
  const SalonEmblem(this.icon, {super.key, this.size = 48});
  final IconData icon;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: size,
      child: Stack(alignment: Alignment.center, children: [
        Container(
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xffead9d1)))),
        Container(
            width: size * .82,
            height: size * .82,
            decoration:
                const BoxDecoration(shape: BoxShape.circle, color: salonRose)),
        Icon(icon, color: salonWine, size: size * .42),
        Positioned(
            right: 0,
            top: 0,
            child: Icon(Icons.auto_awesome_rounded,
                size: size * .24, color: const Color(0xffac7242))),
      ]));
}

class SalonInitials extends StatelessWidget {
  const SalonInitials(this.name, {super.key, this.radius = 23});
  final String name;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2);
    final initials = parts
        .map((s) => s.characters.first)
        .join()
        .replaceAll('i', 'İ')
        .toUpperCase();
    return ExcludeSemantics(
        child: CircleAvatar(
            radius: radius,
            backgroundColor: salonRose,
            child: Padding(
                padding: EdgeInsets.all(radius * .22),
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(initials.isEmpty ? 'K' : initials,
                        style: TextStyle(
                            fontFamily: 'Bodoni',
                            color: salonWine,
                            fontWeight: FontWeight.w600,
                            fontSize: radius * .81))))));
  }
}
