import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme/app_colors.dart';
import '../../camera/companion/extensions_controller.dart';
import '../../camera/companion/extensions_protocol.dart';
import '../film_workbench/companion_providers.dart';
import 'extensions_providers.dart';
import 'camera_availability.dart';
import 'torn_session_panel.dart';

class CameraExtensions extends ConsumerStatefulWidget {
  const CameraExtensions({super.key, this.active = true});
  final bool active;
  @override
  ConsumerState<CameraExtensions> createState() => _CameraExtensionsState();
}

class _CameraExtensionsState extends ConsumerState<CameraExtensions> {
  CameraExtensionsController? _loaded;
  String? _expandedGroup;
  static const _groups = {
    '功能': Icons.toggle_on_outlined,
    '效果': Icons.auto_awesome_outlined,
    '水印': Icons.approval_outlined,
    '焦距': Icons.center_focus_weak,
    '画幅': Icons.crop_free,
  };

  @override
  Widget build(BuildContext context) {
    ref.watch(companionIdentityHydrationProvider);
    final controller = ref.watch(cameraExtensionsControllerProvider),
        connected = ref.watch(companionNetworkReadyProvider);
    if (widget.active &&
        controller != null &&
        connected &&
        !identical(_loaded, controller)) {
      _loaded = controller;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(controller.refresh());
      });
    }
    return controller == null
        ? _settings(null, connected)
        : ListenableBuilder(
            listenable: controller,
            builder: (context, _) => _settings(controller, connected));
  }

  String _status(CameraExtensionsController? controller, bool connected) {
    if (!connected || controller == null) {
      return controller?.pending == true
          ? '结果待核对 · 重新连接后核对'
          : controller == null
              ? m10vServiceUnavailableHint
              : '未连接 · 连接相机后读取机身设置';
    }
    if (controller.working && controller.pending) return '设置处理中，请勿重复提交';
    if (controller.pending) {
      return controller.message ?? '结果待核对，请勿重复提交';
    }
    if (controller.working) return '正在读取机身设置…';
    if (controller.message != null) return controller.message!;
    if (controller.snapshot == null) return '尚未读取机身设置';
    if (controller.snapshot!.busy) return '机身忙碌 · 暂不可设置';
    if (!controller.canWrite) return '当前仅可查看 · 请结束拍摄、程序或原图传输后设置';
    return '设置已读取';
  }

  Widget _settings(CameraExtensionsController? controller, bool connected) {
    final available = controller != null && connected;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Text(_status(controller, connected),
                style: TextStyle(color: context.palette.muted, fontSize: 12)),
          ),
          if (available)
            TextButton(
                onPressed: controller.working ? null : controller.refresh,
                child: const Text('重新读取', style: TextStyle(fontSize: 12))),
          if (!available && controller == null)
            TextButton(
                onPressed: () =>
                    ref.invalidate(companionHotspotPairingProvider),
                child: const Text('重试连接', style: TextStyle(fontSize: 12))),
        ]),
        if (available &&
            controller.working &&
            !MediaQuery.disableAnimationsOf(context))
          const LinearProgressIndicator(minHeight: 2),
        if (available && controller.pending)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            child: OutlinedButton(
                onPressed:
                    controller.working ? null : () => _acknowledge(controller),
                child: const Text('核对当前设置')),
          ),
        const SizedBox(height: 8),
        if (available &&
            controller.snapshot?.contractHash == assistContractHash)
          ..._assist(controller),
        for (final group in _groups.entries) ...[
          ListTile(
            key: ValueKey('extension-group-${group.key}'),
            contentPadding: EdgeInsets.zero,
            minLeadingWidth: 16,
            horizontalTitleGap: 12,
            minVerticalPadding: 16,
            leading: Icon(group.value, color: context.palette.text, size: 18),
            title: Text(group.key, style: const TextStyle(fontSize: 14)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(_summary(group.key, available ? controller : null),
                  style: TextStyle(color: context.palette.muted, fontSize: 11)),
            ),
            trailing: Icon(
                _expandedGroup == group.key
                    ? Icons.keyboard_arrow_up
                    : Icons.chevron_right,
                color: context.palette.muted,
                size: 18),
            onTap: () => setState(() {
              _expandedGroup = _expandedGroup == group.key ? null : group.key;
            }),
          ),
          if (_expandedGroup == group.key)
            Padding(
              padding: const EdgeInsets.only(left: 28),
              child: Column(children: [
                if (group.key == '效果') ...[
                  TornSessionPanel(active: widget.active),
                  for (final key in ['vignetteEnabled', 'vignetteStrength'])
                    _field(available ? controller : null, key,
                        extensionFields[key]!),
                ],
                for (final field in extensionFields.entries.where((entry) =>
                    entry.value.group == group.key &&
                    !{
                      'tornSession',
                      'vignetteEnabled',
                      'vignetteStrength',
                      'filmTexture'
                    }.contains(entry.key)))
                  _field(available ? controller : null, field.key, field.value),
                if (group.key == '功能') ...[
                  const ListTile(
                      enabled: false,
                      title: Text('Live'),
                      subtitle: Text('暂不可用')),
                  _half(available ? controller : null),
                ],
              ]),
            ),
          const Divider(height: 1),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 26),
          child: Text('开关机画面暂不支持远程设置',
              style: TextStyle(color: context.palette.muted, fontSize: 11)),
        ),
      ],
    );
  }

  String _summary(String group, CameraExtensionsController? controller) {
    final values = controller?.snapshot?.values;
    switch (group) {
      case '功能':
        return '快切 · Half';
      case '效果':
        return '撕纸效果 · 暗角 · 胶卷印花 · HDF · 边框 · 颗粒 · 漏光 · 模糊';
      case '水印':
        return '时间 · 胶卷名';
      case '焦距':
        final a = values?['focalA'], b = values?['focalB'];
        return a != null && b != null ? '$a mm / $b mm' : '第一档 · 第二档';
      case '画幅':
        if (controller?.unsupported == true ||
            controller?.snapshot != null && !_supported(controller, 'aspect')) {
          return '此项暂不支持';
        }
        final aspect = values?['aspect'];
        return aspect == null
            ? '尚未读取'
            : extensionFields['aspect']!.display(aspect);
      default:
        return '';
    }
  }

  bool _supported(CameraExtensionsController? controller, String key) =>
      controller?.capabilities?.supported.contains(key) == true &&
      controller?.snapshot?.supported.contains(key) == true;

  bool _editable(CameraExtensionsController? controller, String key) =>
      controller != null &&
      controller.canWrite &&
      _supported(controller, key) &&
      controller.snapshot?.values[key] != null &&
      !((key == 'quickSwitchA' || key == 'quickSwitchB') &&
          controller.snapshot?.values['quickSwitch'] == 1);

  List<Widget> _assist(CameraExtensionsController controller) {
    final snapshot = controller.snapshot!;
    final mode = snapshot.values['shootingAssist'];
    final word = snapshot.values['filmAdjustments'];
    final film = snapshot.activeFilmId;
    final tuning = word == null ? null : FilmAdjustments(word);
    return [
      for (final item in [(1, '弱光对焦优化'), (2, '电量百分比')])
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(item.$2),
          subtitle: Text(mode == null ? '机身暂不可用' : '仅本次开机有效，重启后默认开启'),
          value: mode != null && mode & item.$1 != 0,
          onChanged: mode != null && _editable(controller, 'shootingAssist')
              ? (on) => _submit(controller, 'shootingAssist',
                  on ? mode | item.$1 : mode & ~item.$1,
                  revision: snapshot.revision)
              : null,
        ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('DNG 滤镜'),
        subtitle: Text(snapshot.values.containsKey('dngFilter')
            ? '全局保存，关闭后 DNG 保留原厂处理，JPEG 仍应用滤镜'
            : '无法确认机身设置，请检查存储卡后重新读取'),
        value: snapshot.values['dngFilter'] == 1,
        onChanged: _editable(controller, 'dngFilter')
            ? (on) => _submit(controller, 'dngFilter', on ? 1 : 0,
                revision: snapshot.revision)
            : null,
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('本卷调色与白平衡'),
        subtitle: Text(tuning == null
            ? '请先在机身选择可调节的胶卷，再重新读取'
            : tuning.independent
                ? '胶卷 #$film · 独立白平衡 G/M ${tuning.gm}，B/A ${tuning.ba}'
                : '胶卷 #$film · 继承机身白平衡'),
        trailing: const Icon(Icons.tune),
        onTap: tuning != null && _editable(controller, 'filmAdjustments')
            ? () => _editFilm(controller, snapshot, tuning)
            : null,
      ),
      const Divider(),
    ];
  }

  Future<void> _editFilm(CameraExtensionsController controller,
      ExtensionSnapshot snapshot, FilmAdjustments original) async {
    final id = snapshot.activeFilmId!;
    final mono =
        const {75, 291, 314, 315, 328}.contains(id) || id >= 299 && id <= 305;
    var draft = original;
    var gm = draft.independent
        ? draft.gm
        : 14 - (snapshot.values['wbGreenMagenta'] ?? 14);
    var ba = draft.independent
        ? draft.ba
        : 14 - (snapshot.values['wbBlueAmber'] ?? 14);
    final confirmed = await _showConfirmationDialog(
        builder: (dialog) => StatefulBuilder(builder: (context, redraw) {
              Widget slider(String name, int value, int limit,
                      ValueChanged<int> change) =>
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$name  ${value > 0 ? "+" : ""}$value'),
                        Slider(
                            min: -limit.toDouble(),
                            max: limit.toDouble(),
                            divisions: limit * 2,
                            label: '$value',
                            value: value.toDouble(),
                            onChanged: (v) => redraw(() => change(v.round()))),
                      ]);
              return AlertDialog(
                title: Text('调整胶卷 #$id'),
                content: SizedBox(
                    width: 340,
                    child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (var i = 0; i < 5; i++)
                          if (!mono || i != 2)
                            slider(
                                FilmAdjustments.labels[i],
                                draft.slider(i),
                                4,
                                (value) => draft = draft.withSlider(i, value)),
                        SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('本卷独立白平衡'),
                            subtitle: Text(draft.independent
                                ? '使用下方最终偏移，不叠加机身偏移'
                                : '继承机身白平衡'),
                            value: draft.independent,
                            onChanged: (on) => redraw(() => draft = on
                                ? draft.withBalance(gm, ba)
                                : draft.inherit())),
                        if (draft.independent) ...[
                          slider('绿／洋红 G/M', gm, 14,
                              (v) => draft = draft.withBalance(gm = v, ba)),
                          slider('蓝／琥珀 B/A', ba, 14,
                              (v) => draft = draft.withBalance(gm, ba = v)),
                          TextButton(
                              onPressed: () => redraw(() =>
                                  draft = draft.withBalance(gm = 0, ba = 0)),
                              child: const Text('独立偏移归零')),
                        ],
                      ]),
                    )),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: draft.word == original.word
                          ? null
                          : () => Navigator.pop(dialog, true),
                      child: const Text('保存到本卷')),
                ],
              );
            }));
    if (!mounted || confirmed != true) return;
    if (controller.snapshot?.revision != snapshot.revision ||
        controller != ref.read(cameraExtensionsControllerProvider)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('机身状态已变化，请重新读取后调整')));
      return;
    }
    await _submit(controller, 'filmAdjustments', draft.word,
        revision: snapshot.revision);
  }

  Widget _field(CameraExtensionsController? controller, String key,
      ExtensionField field) {
    final value = controller?.snapshot?.values[key];
    final supported = _supported(controller, key);
    final pairedEdit = (key == 'quickSwitchA' || key == 'quickSwitchB') &&
        controller?.snapshot?.values['quickSwitch'] == 1;
    final enabled = _editable(controller, key);
    if (key == 'vignetteEnabled') {
      return SwitchListTile(
        key: const ValueKey('extension-field-vignetteEnabled'),
        contentPadding: EdgeInsets.zero,
        title: const Text('暗角'),
        subtitle: !supported ? const Text('此项暂不支持') : null,
        value: value == 1,
        onChanged: enabled
            ? (on) => _submit(controller!, key, on ? 1 : 0,
                revision: controller.snapshot!.revision)
            : null,
      );
    }
    return ListTile(
      key: ValueKey('extension-field-$key'),
      contentPadding: EdgeInsets.zero,
      enabled: enabled,
      title: Text(field.label, style: const TextStyle(fontSize: 14)),
      subtitle: pairedEdit
          ? const Text('先关闭快切再修改配对', style: TextStyle(fontSize: 11))
          : controller?.snapshot != null && !supported
              ? const Text('此项暂不支持', style: TextStyle(fontSize: 11))
              : field.runtime
                  ? Text(key == 'quickSwitch' ? '重启后关闭' : '当前机身状态',
                      style: const TextStyle(fontSize: 11))
                  : null,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .32),
            child: Text(supported && value != null ? field.display(value) : '—',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13,
                    color: enabled
                        ? context.palette.text
                        : context.palette.muted))),
        const SizedBox(width: 6),
        if (enabled)
          Icon(Icons.chevron_right, size: 18, color: context.palette.muted),
      ]),
      onTap: enabled ? () => _choose(controller!, key, field) : null,
    );
  }

  Widget _half(CameraExtensionsController? controller) {
    final value = controller?.snapshot?.values['aspect'];
    return ListTile(
        key: const ValueKey('extension-half'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Half', style: TextStyle(fontSize: 14)),
        subtitle: const Text('两次拍摄拼接', style: TextStyle(fontSize: 11)),
        trailing: value == null
            ? const Text('—')
            : Switch(
                value: value == 6,
                onChanged: _editable(controller, 'aspect')
                    ? (enabled) => _submit(
                        controller!, 'aspect', enabled ? 6 : 0,
                        revision: controller.snapshot!.revision)
                    : null));
  }

  Future<void> _choose(CameraExtensionsController controller, String key,
      ExtensionField field) async {
    final revision = controller.snapshot!.revision;
    final options = (field.choices?.keys.toList() ??
            [for (var i = field.min; i <= field.max; i++) i])
        .where((value) => controller.capabilities?.accepts(key, value) == true)
        .toList();
    final value = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        isScrollControlled: true,
        builder: (sheet) => ListenableBuilder(
            listenable: controller,
            builder: (sheet, _) => SafeArea(
                child: ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(sheet).height * .72),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(field.label,
                              style: Theme.of(sheet).textTheme.titleLarge)),
                      Flexible(
                          child: ListView(shrinkWrap: true, children: [
                        for (final value in options)
                          RadioListTile<int>(
                              title: Text(field.display(value)),
                              value: value,
                              groupValue: controller.snapshot?.values[key],
                              onChanged: _editable(controller, key) &&
                                      controller.snapshot?.revision == revision
                                  ? (value) => Navigator.pop(sheet, value)
                                  : null)
                      ]))
                    ])))));
    if (!mounted ||
        value == null ||
        value == controller.snapshot?.values[key]) {
      return;
    }
    await _submit(controller, key, value, revision: revision);
  }

  Future<void> _submit(
      CameraExtensionsController controller, String key, int value,
      {required String revision}) async {
    if (!mounted ||
        !_editable(controller, key) ||
        controller.snapshot?.revision != revision) return;
    await controller.set(key, value, expectedRevision: revision);
    if (mounted && controller.message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(controller.message!)));
    }
  }

  Future<bool?> _showConfirmationDialog({required WidgetBuilder builder}) {
    if (!MediaQuery.disableAnimationsOf(context)) {
      return showDialog<bool>(context: context, builder: builder);
    }
    return showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      transitionDuration: Duration.zero,
      pageBuilder: (dialog, _, __) => SafeArea(child: builder(dialog)),
    );
  }

  Future<void> _acknowledge(CameraExtensionsController controller) async {
    final confirmed = await _showConfirmationDialog(
        builder: (dialog) => AlertDialog(
                title: const Text('核对当前设置'),
                content: const Text('重新读取机身。未决操作需重启相机后再核对，不会重复提交。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('重新读取'))
                ]));
    if (confirmed == true && mounted) {
      await controller.acknowledgeCurrentState();
    }
  }
}
