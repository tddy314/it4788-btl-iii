import 'dart:async';

import 'package:flutter/widgets.dart';

Timer monitorBlocks(BuildContext context, void Function() check) =>
    Timer.periodic(const Duration(seconds: 3), (_) {
      if (context.mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          TickerMode.valuesOf(context).enabled &&
          ModalRoute.of(context)?.isCurrent == true) {
        check();
      }
    });
