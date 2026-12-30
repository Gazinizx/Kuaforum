import 'package:flutter/material.dart';

const salonWine = Color(0xFF862541);
const salonInk = Color(0xFF36212A);
const salonRose = Color(0xFFF9E4E7);
const _cream = Color(0xFFFFF8F5);
const _line = Color(0xFFEAD9DC);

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
  final base = ThemeData(useMaterial3: true, colorScheme: colors);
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
        titleTextStyle: TextStyle(
            color: salonInk,
            fontWeight: FontWeight.w700,
            fontSize: 20,
            letterSpacing: -.4)),
    textTheme: base.textTheme.copyWith(
        headlineSmall: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 25,
            letterSpacing: -.75,
            color: salonInk),
        titleMedium: const TextStyle(
            fontSize: 17, fontWeight: FontWeight.w700, color: salonInk)),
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
            fontSize: 13, color: salonInk, fontWeight: FontWeight.w600)),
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
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.bold
                : FontWeight.w500,
            color:
                states.contains(WidgetState.selected) ? salonWine : salonInk))),
    dividerTheme: const DividerThemeData(color: _line, thickness: 1),
    snackBarTheme: const SnackBarThemeData(
        backgroundColor: salonInk, behavior: SnackBarBehavior.floating),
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
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.7,
                    color: salonInk))),
        const SizedBox(width: 10),
        CircleAvatar(
            radius: 20,
            backgroundColor: salonRose,
            child: Icon(icon, color: salonWine, size: 21)),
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
        CircleAvatar(
            radius: 28,
            backgroundColor: salonRose,
            child: Icon(icon, color: salonWine, size: 26)),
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
