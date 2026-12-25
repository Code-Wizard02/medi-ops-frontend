import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../core/router/app_router.dart';
import '../features/auth/presentation/cubits/auth_cubit.dart';
import '../features/auth/presentation/cubits/auth_state.dart';
import '../features/organizations/presentation/cubits/organizations_cubit.dart';
import '../l10n/app_localizations.dart';
import '../shared/theme/app_theme.dart';
import '../ui/clinic_theme.dart';
import 'cubits/settings_cubit.dart';
import 'cubits/settings_state.dart';
import 'di/service_locator.dart';

class MediopsApp extends StatelessWidget {
  const MediopsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => serviceLocator<AuthCubit>()..initialize(), lazy: false),
        BlocProvider(create: (_) => serviceLocator<SettingsCubit>()),
        BlocProvider(create: (_) => serviceLocator<OrganizationsCubit>()),
      ],
      // La organización activa es de cada usuario: se vuelve a leer al iniciar
      // sesión, también al recargar la página o al cambiar de cuenta.
      child: BlocListener<AuthCubit, AuthState>(
        listenWhen: (previous, current) => previous is! Authenticated && current is Authenticated,
        listener: (context, state) =>
            context.read<OrganizationsCubit>().fetchActiveOrganizationId(),
        child: BlocBuilder<SettingsCubit, SettingsState>(
          builder: (context, state) {
            final light = clinicTheme(state.colorPalette, Brightness.light);
            final dark = clinicTheme(state.colorPalette, Brightness.dark);

            return ShadApp.router(
              title: 'Mediops',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.shad(light),
              darkTheme: AppTheme.shad(dark),
              themeMode: state.themeMode,
              // El brillo efectivo lo decide shadcn (también en modo sistema).
              materialThemeBuilder: (context, theme) =>
                  AppTheme.material(theme.brightness == Brightness.dark ? dark : light),
              locale: state.locale,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [Locale('en'), Locale('es')],
              routerDelegate: appRouter.routerDelegate,
              routeInformationParser: appRouter.routeInformationParser,
              routeInformationProvider: appRouter.routeInformationProvider,
              backButtonDispatcher: appBackButtonDispatcher,
            );
          },
        ),
      ),
    );
  }
}
