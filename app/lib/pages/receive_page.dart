import 'dart:async';

import 'package:common/model/device.dart';
import 'package:common/model/dto/file_dto.dart';
import 'package:common/model/session_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/color_mode.dart';
import 'package:localsend_app/model/state/server/receive_request_state.dart';
import 'package:localsend_app/pages/receive_options_page.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/network/server/controller/receive_request_controller.dart';
import 'package:localsend_app/provider/selection/selected_receiving_files_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/device_type_ext.dart';
import 'package:localsend_app/util/favorites.dart';
import 'package:localsend_app/util/ip_helper.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/taskbar_helper.dart';
import 'package:localsend_app/util/ui/snackbar.dart';
import 'package:localsend_app/widget/device_bage.dart';
import 'package:localsend_app/widget/responsive_list_view.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:url_launcher/url_launcher.dart';

class ReceivePageVm {
  final SessionStatus? status;
  final Device sender;
  final bool showSenderInfo;
  final List<FileDto> files;
  final String? message;
  final bool isLink;

  ReceivePageVm({
    required this.status,
    required this.sender,
    required this.showSenderInfo,
    required this.files,
    required this.message,
  }) : isLink = message != null && !message.trim().contains(RegExp(r'\s')) && (Uri.tryParse(message.trim())?.isAbsolute ?? false);
}

class ReceivePage extends StatefulWidget {
  final ReduxProvider<ReceiveRequestController, ReceiveRequestState?> controllerProvider;

  const ReceivePage(this.controllerProvider);

  @override
  State<ReceivePage> createState() => _ReceivePageState();
}

class _ReceivePageState extends State<ReceivePage> with Refena {
  bool _showFullIp = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch(
      widget.controllerProvider,
      listener: (prev, next) {
        if (prev?.status != next?.status && next?.status != null) {
          // ignore: discarded_futures
          TaskbarHelper.visualizeStatus(next!.status);
        }
      },
    );

    if (state == null) {
      return const Scaffold(
        body: SizedBox(),
      );
    }

    final vm = ReceivePageVm(
      status: state.status,
      sender: state.sender,
      showSenderInfo: state.showSenderInfo,
      files: state.files,
      message: state.message,
    );

    final senderFavoriteEntry = ref.watch(favoritesProvider.select((s) => s.findDevice(vm.sender)));

    return ViewModelBuilder(
      provider: (ref) => widget.controllerProvider,
      onFirstFrame: (context, _) {
        ref.notifier(selectedReceivingFilesProvider).setFiles(vm.files);
        ref.redux(widget.controllerProvider).dispatch(InitializeReceiveRequestAction());
      },
      dispose: (ref) {
        ref.dispose(widget.controllerProvider);
        unawaited(TaskbarHelper.clearProgressBar());
      },
      builder: (context, _) {
        return PopScope(
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) {
              _dispatchDecline();
            }
          },
          canPop: true,
          child: Scaffold(
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: ResponsiveListView.defaultMaxWidth),
                  child: Builder(
                    builder: (context) {
                      final height = MediaQuery.of(context).size.height;
                      final smallUi = vm.message != null && height < 600;
                      return Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20, vertical: smallUi ? 20 : 30),
                        child: Column(
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (vm.showSenderInfo && !smallUi)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: Icon(vm.sender.deviceType.icon, size: 64),
                                    ),
                                  Builder(
                                    builder: (context) {
                                      final alias = senderFavoriteEntry?.alias ?? vm.sender.alias;
                                      if (alias.isEmpty) {
                                        return Text('', style: TextStyle(fontSize: smallUi ? 32 : 48));
                                      }
                                      return FittedBox(
                                        child: Text(
                                          alias,
                                          style: TextStyle(fontSize: smallUi ? 32 : 48),
                                          textAlign: TextAlign.center,
                                        ),
                                      );
                                    },
                                  ),
                                  if (vm.showSenderInfo) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        InkWell(
                                          onTap: () {
                                            setState(() {
                                              _showFullIp = !_showFullIp;
                                            });
                                          },
                                          child: DeviceBadge(
                                            backgroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                                            foregroundColor: Theme.of(context).colorScheme.onInverseSurface,
                                            label: switch (vm.sender.ip) {
                                              String ip => _showFullIp ? ip : '#${ip.visualId}',
                                              null => 'WebRTC',
                                            },
                                          ),
                                        ),
                                        if (vm.sender.deviceModel != null) ...[
                                          const SizedBox(width: 10),
                                          DeviceBadge(
                                            backgroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                                            foregroundColor: Theme.of(context).colorScheme.onInverseSurface,
                                            label: vm.sender.deviceModel!,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 40),
                                  Text(
                                    vm.message != null
                                        ? (vm.isLink ? t.receivePage.subTitleLink : t.receivePage.subTitleMessage)
                                        : t.receivePage.subTitle(n: vm.files.length),
                                    style: smallUi ? null : Theme.of(context).textTheme.titleLarge,
                                    textAlign: TextAlign.center,
                                  ),
                                  if (vm.message != null)
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(top: 20),
                                          child: SizedBox(
                                            height: 100,
                                            child: Card(
                                              child: SingleChildScrollView(
                                                child: Padding(
                                                  padding: const EdgeInsets.all(10),
                                                  child: SelectableText(
                                                    vm.message!,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            ElevatedButton(
                                              onPressed: () {
                                                unawaited(
                                                  Clipboard.setData(ClipboardData(text: vm.message!)),
                                                );
                                                if (checkPlatformIsDesktop()) {
                                                  context.showSnackBar(t.general.copiedToClipboard);
                                                }
                                                _dispatchAccept({});
                                              },
                                              child: Text(t.general.copy),
                                            ),
                                            if (vm.isLink)
                                              Padding(
                                                padding: const EdgeInsetsDirectional.only(start: 20),
                                                child: ElevatedButton(
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Theme.of(context).colorScheme.primary,
                                                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                                                  ),
                                                  onPressed: () {
                                                    // ignore: discarded_futures
                                                    launchUrl(Uri.parse(vm.message!), mode: LaunchMode.externalApplication);
                                                    _dispatchAccept({});
                                                  },
                                                  child: Text(t.general.open),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                            _Actions(vm, widget.controllerProvider),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _dispatchAccept(Map<String, String> selectedFiles) {
    ref.redux(widget.controllerProvider).dispatch(AcceptReceiveRequestAction(selectedFiles: selectedFiles));
  }

  void _dispatchDecline() {
    ref.redux(widget.controllerProvider).dispatch(DeclineReceiveRequestAction());
  }
}

class _Actions extends StatelessWidget {
  final ReceivePageVm vm;
  final ReduxProvider<ReceiveRequestController, ReceiveRequestState?> controllerProvider;

  const _Actions(this.vm, this.controllerProvider);

  @override
  Widget build(BuildContext context) {
    final selectedFiles = context.watch(selectedReceivingFilesProvider);
    final colorMode = context.watch(settingsProvider.select((state) => state.colorMode));

    if (vm.message != null) {
      return Center(
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurface,
          ),
          onPressed: () {
            context.ref.redux(controllerProvider).dispatch(AcceptReceiveRequestAction(selectedFiles: {}));
          },
          icon: const Icon(Icons.close),
          label: Text(t.general.close),
        ),
      );
    }

    if (vm.status == SessionStatus.canceledBySender) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(
              t.receivePage.canceled,
              style: TextStyle(color: Theme.of(context).colorScheme.warning),
              textAlign: TextAlign.center,
            ),
          ),
          Center(
            child: ElevatedButton.icon(
              onPressed: () {
                context.ref.redux(controllerProvider).dispatch(CloseReceiveRequestAction());
              },
              icon: const Icon(Icons.check_circle),
              label: Text(t.general.close),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: () async {
              await context.push(() => ReceiveOptionsPage(vm, controllerProvider));
            },
            icon: const Icon(Icons.settings),
            label: Text(t.receiveOptionsPage.title),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                elevation: colorMode == ColorMode.yaru ? 0 : null,
                backgroundColor: colorMode == ColorMode.yaru ? Theme.of(context).colorScheme.surface : Theme.of(context).colorScheme.error,
                foregroundColor: colorMode == ColorMode.yaru ? Theme.of(context).colorScheme.onSurface : Theme.of(context).colorScheme.onError,
              ),
              onPressed: () {
                context.ref.redux(controllerProvider).dispatch(DeclineReceiveRequestAction());
              },
              icon: const Icon(Icons.close),
              label: Text(t.general.decline),
            ),
            const SizedBox(width: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
              ),
              onPressed: selectedFiles.isEmpty
                  ? null
                  : () {
                      context.ref.redux(controllerProvider).dispatch(AcceptReceiveRequestAction(selectedFiles: selectedFiles));
                    },
              icon: const Icon(Icons.check_circle),
              label: Text(t.general.accept),
            ),
          ],
        ),
      ],
    );
  }
}
