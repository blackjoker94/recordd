import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/di/service_locator.dart';
import 'core/l10n/app_locale_cubit.dart';
import 'core/l10n/app_locale_state.dart';
import 'core/theme/app_theme.dart';
import 'features/call_recorder/presentation/cubit/call_recorder_cubit.dart';
import 'features/call_recorder/presentation/screens/call_recorder_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDependencies();
  runApp(const RecorddApp());
}

class RecorddApp extends StatelessWidget {
  const RecorddApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AppLocaleCubit>(
          create: (_) => getIt<AppLocaleCubit>()..load(),
        ),
        BlocProvider<CallRecorderCubit>(
          create: (_) => getIt<CallRecorderCubit>()..initialize(),
        ),
      ],
      child: BlocConsumer<AppLocaleCubit, AppLocaleState>(
        listenWhen: (prev, curr) => prev.language != curr.language,
        listener: (context, localeState) {
          context
              .read<CallRecorderCubit>()
              .setNativeLanguage(localeState.language.code);
        },
        builder: (context, localeState) {
          return MaterialApp(
            title: 'recordd',
            debugShowCheckedModeBanner: false,
            locale: Locale(localeState.language.code),
            supportedLocales: const <Locale>[
              Locale('en'),
              Locale('ar'),
            ],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.dark(localeState.isArabic),
            home: const CallRecorderScreen(),
          );
        },
      ),
    );
  }
}
