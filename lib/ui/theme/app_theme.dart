import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../../settings.dart';
import 'cover_palette.dart';
import 'look.dart';

const _neutral = Color(0xff17181a);
const _deezer = Color(0xff1f1a16);

/// Colors of pages that don't belong to one cover. Calm surfaces, the accent
/// comes from the playing cover, or from the primary color in the settings.
ColorScheme appScheme(Settings settings, CoverPalette? playing) {
  final fixed = CoverPalette(settings.primaryColor, settings.primaryColor);
  final palette = settings.coverColors ? (playing ?? fixed) : fixed;
  return palette.scheme(
    settings.isDark ? Brightness.dark : Brightness.light,
    fallback: settings.primaryColor,
    surface: settings.activeTheme == Themes.Deezer ? _deezer : _neutral,
    black: settings.activeTheme == Themes.Black,
  );
}

/// Colors of a page that belongs to a cover (album, player...)
ColorScheme coverScheme(Settings settings, CoverPalette palette) =>
    palette.scheme(
      settings.isDark ? Brightness.dark : Brightness.light,
      fallback: settings.primaryColor,
      black: settings.activeTheme == Themes.Black,
    );

TextTheme _textTheme(Settings settings, ColorScheme c) {
  const heavy = FontWeight.w900;
  const bold = FontWeight.w700;
  const text = TextTheme(
    displaySmall: TextStyle(
      fontSize: 38,
      fontWeight: heavy,
      height: 1.08,
      letterSpacing: -.8,
    ),
    headlineLarge: TextStyle(
      fontSize: 32,
      fontWeight: heavy,
      height: 1.15,
      letterSpacing: -.6,
    ),
    headlineMedium: TextStyle(
      fontSize: 28,
      fontWeight: heavy,
      height: 1.18,
      letterSpacing: -.4,
    ),
    headlineSmall: TextStyle(
      fontSize: 23,
      fontWeight: heavy,
      height: 1.2,
      letterSpacing: -.2,
    ),
    titleLarge: TextStyle(fontSize: 20, fontWeight: bold, height: 1.25),
    titleMedium: TextStyle(fontSize: 16, fontWeight: bold, height: 1.25),
    titleSmall: TextStyle(fontSize: 14.5, fontWeight: bold, height: 1.25),
    bodyLarge: TextStyle(fontSize: 16, height: 1.3),
    bodyMedium: TextStyle(fontSize: 14.5, height: 1.35),
    bodySmall: TextStyle(fontSize: 13, height: 1.3),
    labelLarge: TextStyle(fontSize: 15, fontWeight: bold, height: 1.2),
    labelMedium: TextStyle(fontSize: 13, fontWeight: bold, height: 1.2),
    labelSmall: TextStyle(fontSize: 11.5, height: 1.2),
  );
  final font = settings.font == 'Deezer'
      ? text.apply(fontFamily: 'MabryPro')
      : GoogleFonts.getTextTheme(settings.font, text);
  return font.apply(bodyColor: c.onSurface, displayColor: c.onSurface);
}

SystemUiOverlayStyle systemBars(Brightness brightness) {
  final icons = brightness == Brightness.dark
      ? Brightness.light
      : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: brightness,
    statusBarIconBrightness: icons,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

ThemeData buildTheme(Settings settings, ColorScheme c) {
  const look = Look.cover;
  final text = _textTheme(settings, c);
  final faint = c.onSurface.withValues(alpha: .38);
  OutlineInputBorder field(BorderSide side) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(look.cardRadius),
    borderSide: side,
  );
  ButtonStyle button([Color? background, Color? foreground]) => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 22, vertical: 10),
    ),
    textStyle: WidgetStatePropertyAll(text.labelLarge),
    shape: const WidgetStatePropertyAll(StadiumBorder()),
  );

  return ThemeData(
    brightness: c.brightness,
    colorScheme: c,
    textTheme: text,
    primaryTextTheme: text,
    primaryColor: c.primary,
    scaffoldBackgroundColor: c.surface,
    canvasColor: c.surfaceContainer,
    disabledColor: faint,
    dividerColor: c.outlineVariant,
    extensions: const [look],
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: c.surface,
      foregroundColor: c.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.headlineSmall,
      actionsPadding: const EdgeInsets.only(right: 8),
      systemOverlayStyle: systemBars(c.brightness),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: look.margin),
      titleTextStyle: text.bodyLarge,
      subtitleTextStyle: text.bodySmall!.copyWith(color: c.onSurfaceVariant),
      leadingAndTrailingTextStyle: text.bodySmall!.copyWith(
        color: c.onSurfaceVariant,
      ),
      iconColor: c.onSurfaceVariant,
      selectedColor: c.primary,
      horizontalTitleGap: 14,
      minVerticalPadding: 8,
      minLeadingWidth: 24,
    ),
    iconTheme: IconThemeData(color: c.onSurface),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: c.onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button()),
    elevatedButtonTheme: ElevatedButtonThemeData(style: button()),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button().copyWith(
        side: WidgetStatePropertyAll(BorderSide(color: c.outlineVariant)),
        foregroundColor: WidgetStatePropertyAll(c.onSurface),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        textStyle: WidgetStatePropertyAll(text.labelLarge),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? faint : c.primary,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.primary,
      foregroundColor: c.onPrimary,
      elevation: 0,
      highlightElevation: 0,
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Icon(Icons.check_rounded, color: c.primary)
            : null,
      ),
    ),
    sliderTheme: SliderThemeData(
      // ignore: deprecated_member_use
      year2023: false,
      activeTrackColor: c.primary,
      thumbColor: c.primary,
      inactiveTrackColor: c.onSurface.withValues(alpha: .18),
      activeTickMarkColor: c.onPrimary.withValues(alpha: .5),
      inactiveTickMarkColor: c.onSurface.withValues(alpha: .4),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.primary,
      linearTrackColor: c.onSurface.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(4),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      //On a page as well as in a dialog
      fillColor: c.onSurface.withValues(alpha: .08),
      hintStyle: text.bodyLarge!.copyWith(color: c.onSurfaceVariant),
      labelStyle: text.bodyLarge!.copyWith(color: c.onSurfaceVariant),
      prefixIconColor: c.onSurfaceVariant,
      suffixIconColor: c.onSurfaceVariant,
      border: field(BorderSide.none),
      enabledBorder: field(BorderSide.none),
      focusedBorder: field(BorderSide(color: c.primary, width: 2)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceContainerHigh,
      shape: rounded(look.sheetRadius),
      titleTextStyle: text.headlineSmall,
      contentTextStyle: text.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surfaceContainerLow,
      modalBackgroundColor: c.surfaceContainerLow,
      dragHandleColor: c.onSurface.withValues(alpha: .3),
      elevation: 0,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(look.sheetRadius),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surfaceContainerHighest,
      elevation: 6,
      shape: rounded(look.cardRadius + 2),
      labelTextStyle: WidgetStatePropertyAll(text.bodyLarge),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.onSurface.withValues(alpha: .08),
      selectedColor: c.primary,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: text.labelMedium,
      secondaryLabelStyle: text.labelMedium!.copyWith(color: c.onPrimary),
      checkmarkColor: c.onPrimary,
      iconTheme: IconThemeData(color: c.onSurfaceVariant, size: 18),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    ),
    tabBarTheme: TabBarThemeData(
      labelStyle: text.labelLarge,
      unselectedLabelStyle: text.labelLarge!.copyWith(
        fontWeight: FontWeight.w400,
      ),
      labelColor: c.onSurface,
      unselectedLabelColor: c.onSurfaceVariant,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.label,
    ),
    dividerTheme: DividerThemeData(
      color: c.outlineVariant,
      thickness: 1,
      space: 24,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => c.primary.withValues(
          alpha: s.contains(WidgetState.dragged) ? 1 : .65,
        ),
      ),
      radius: const Radius.circular(4),
      thickness: const WidgetStatePropertyAll(6),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: c.primary,
      textColor: c.onSurface,
      collapsedIconColor: c.onSurfaceVariant,
    ),
  );
}
