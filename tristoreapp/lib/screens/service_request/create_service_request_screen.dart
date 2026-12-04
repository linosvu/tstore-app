import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tstore/core/constants/app_spacing.dart';
import 'package:tstore/core/localization/app_localizations.dart';
import 'package:tstore/core/utils/keyboard_utils.dart';
import 'package:tstore/core/utils/media_upload_flow.dart';
import 'package:tstore/core/widgets/app_messenger.dart';
import 'package:tstore/core/widgets/media_picker_sheet.dart';
import 'package:tstore/providers/auth_provider.dart';
import 'package:tstore/providers/service_requests_provider.dart';
import 'package:tstore/widgets/ui/section_card.dart';
import 'package:tstore/widgets/ui/ts_dropdown_field.dart';

import 'service_ui.dart';
import 'repair_ticket_screen.dart';
import 'widgets/fee_field.dart';
import 'widgets/service_customer_phone_field.dart';

class CreateServiceRequestScreen extends StatefulWidget {
  const CreateServiceRequestScreen({
    super.key,
    this.defaultTicketType = 'online',
  });

  final String defaultTicketType;

  @override
  State<CreateServiceRequestScreen> createState() =>
      _CreateServiceRequestScreenState();
}

class _CreateServiceRequestScreenState extends State<CreateServiceRequestScreen> {
  String _channel = 'phone';
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _customerNoteCtrl = TextEditingController();
  final _buyerNameCtrl = TextEditingController();
  final _buyerPhoneCtrl = TextEditingController();
  final _buyerAddressCtrl = TextEditingController();
  final _productCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final _issueCtrl = TextEditingController();
  String _appointmentTime = formatAppointmentTimeOfDay(defaultAppointmentTime);

  late String _ticketType;
  bool _isFree = true;
  int _feeAmount = 0;
  DateTime _appointmentDate = DateTime.now().add(const Duration(days: 1));
  String? _managerUserId;
  String? _creatorName;
  List<(String, String)> _users = [];
  final List<Map<String, String>> _attachments = [];
  bool _loadingUsers = false;
  bool _submitting = false;
  bool _uploading = false;
  bool get _attachmentRequired => _ticketType != 'online' && _ticketType != 'onsite';

  @override
  void initState() {
    super.initState();
    final def = widget.defaultTicketType;
    _ticketType = def == 'repair'
        ? 'repair'
        : (supportTicketTypes.contains(def) ? def : 'online');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final me = context.read<AuthProvider>().user;
      if (me != null) {
        setState(() {
          _managerUserId = me.id;
          _creatorName =
              (me.fullName.trim().isNotEmpty ? me.fullName : me.email).trim();
        });
      }
      _loadUsers();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _customerNoteCtrl.dispose();
    _buyerNameCtrl.dispose();
    _buyerPhoneCtrl.dispose();
    _buyerAddressCtrl.dispose();
    _productCtrl.dispose();
    _serialCtrl.dispose();
    _issueCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _loadingUsers = true);
    try {
      final api = context.read<AuthProvider>().api;
      final res = await api.get<Map<String, dynamic>>(
        '/admin/users',
        queryParameters: {'page': 1, 'limit': 100},
      );
      final items = res.data?['items'];
      final list = <(String, String)>[];
      if (items is List) {
        for (final e in items) {
          if (e is! Map<String, dynamic>) continue;
          final id = e['id'] as String?;
          final name = e['fullName'] as String? ?? '';
          final active = e['isActive'] as bool? ?? true;
          if (id != null && active) {
            list.add((id, name.isEmpty ? id : name));
          }
        }
      }
      if (mounted) setState(() => _users = list);
    } finally {
      if (mounted) setState(() => _loadingUsers = false);
    }
  }

  Future<void> _pickAttachments() async {
    final picks = await showMediaPickerSheet(context, allowVideo: true);
    if (picks == null || picks.isEmpty || !mounted) return;
    setState(() => _uploading = true);
    final api = context.read<AuthProvider>().api;
    try {
      var anyFail = false;
      for (final pick in picks) {
        final uploaded = await uploadPickedMedia(pick: pick, api: api);
        if (uploaded == null) {
          anyFail = true;
          continue;
        }
        _attachments.add({
          'url': uploaded.url,
          'mediaType': uploaded.mediaType,
        });
      }
      if (anyFail && mounted) {
        AppMessenger.showSnackBar(
          context,
          const SnackBar(
            content: Text('Một số ảnh/video không tải lên được. Thử video ngắn hơn.'),
          ),
        );
      }
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _appointmentDate,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _appointmentDate = d);
  }

  Future<void> _submit(AppLocalizations l10n) async {
    if (_nameCtrl.text.trim().isEmpty ||
        _phoneCtrl.text.trim().isEmpty ||
        _productCtrl.text.trim().isEmpty ||
        _issueCtrl.text.trim().isEmpty) {
      AppMessenger.showSnackBar(
        context,
        const SnackBar(content: Text('Nhập đủ khách, SĐT, sản phẩm và lỗi.')),
      );
      return;
    }
    if (_managerUserId == null) {
      AppMessenger.showSnackBar(
        context,
        const SnackBar(content: Text('Chọn nhân viên quản lý.')),
      );
      return;
    }
    if (_attachmentRequired && _attachments.isEmpty) {
      AppMessenger.showSnackBar(
        context,
        const SnackBar(content: Text('Cần đính kèm ít nhất một ảnh/video.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final body = <String, dynamic>{
        'channel': _channel,
        'customerName': _nameCtrl.text.trim(),
        'customerPhone': _phoneCtrl.text.trim(),
        if (_addressCtrl.text.trim().isNotEmpty)
          'customerAddress': _addressCtrl.text.trim(),
        if (_customerNoteCtrl.text.trim().isNotEmpty)
          'customerNote': _customerNoteCtrl.text.trim(),
        if (_buyerNameCtrl.text.trim().isNotEmpty)
          'buyerName': _buyerNameCtrl.text.trim(),
        if (_buyerPhoneCtrl.text.trim().isNotEmpty)
          'buyerPhone': _buyerPhoneCtrl.text.trim(),
        if (_buyerAddressCtrl.text.trim().isNotEmpty)
          'buyerAddress': _buyerAddressCtrl.text.trim(),
        'productName': _productCtrl.text.trim(),
        if (_serialCtrl.text.trim().isNotEmpty)
          'productSerial': _serialCtrl.text.trim(),
        'issueDescription': _issueCtrl.text.trim(),
        'attachments': _attachments,
        'managerUserId': _managerUserId,
        'ticketType': _ticketType,
        'isFree': _isFree,
        'feeAmount': _isFree ? 0 : _feeAmount,
        'appointmentDate': yyyyMmDd(_appointmentDate),
        'appointmentSlot': _appointmentTime,
        // NV hỗ trợ HTO/HTN: API mặc định chưa gán. SC mặc định người tạo.
      };
      final created =
          await context.read<ServiceRequestsProvider>().createRequest(body);
      if (!mounted) return;
      if (created != null) {
        AppMessenger.showSnackBar(
          context,
          SnackBar(content: Text(l10n.serviceRequestCreated)),
        );
        final ticketId = created.latestTicket?.id;
        if (_ticketType == 'repair' && ticketId != null) {
          await Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => RepairTicketScreen(ticketId: ticketId),
            ),
          );
        } else {
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) {
        AppMessenger.showSnackBar(
          context,
          SnackBar(
            content: Text(
              'Không tạo được: ${ServiceRequestsProvider.dioMessage(e)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final userIds = _users.map((e) => e.$1).toList();
    final nameOf = {for (final u in _users) u.$1: u.$2};

    return Scaffold(
      appBar: AppBar(title: Text(l10n.serviceRequestCreate)),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
        children: [
          SectionCard(
            title: 'Người tạo yêu cầu',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text(
                _creatorName?.isNotEmpty == true ? _creatorName! : '—',
              ),
              subtitle: const Text('Tự động theo tài khoản đăng nhập'),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: l10n.serviceChannel,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in serviceRequestChannels)
                  ChoiceChip(
                    label: Text(channelLabel(c)),
                    selected: _channel == c,
                    onSelected: (_) => setState(() => _channel = c),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: l10n.serviceCustomerSection,
            child: Column(
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration:
                      InputDecoration(labelText: l10n.repairCustomerName),
                ),
                const SizedBox(height: 8),
                ServiceCustomerPhoneField(
                  phone: _phoneCtrl,
                  name: _nameCtrl,
                  address: _addressCtrl,
                  label: l10n.repairCustomerPhone,
                  enabled: !_submitting,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _addressCtrl,
                  decoration: InputDecoration(labelText: l10n.serviceAddress),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Người mua hàng',
            child: Column(
              children: [
                TextField(
                  controller: _buyerNameCtrl,
                  decoration: const InputDecoration(labelText: 'Tên người mua'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _buyerPhoneCtrl,
                  decoration: const InputDecoration(labelText: 'SĐT người mua'),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _buyerAddressCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Địa chỉ người mua'),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: l10n.serviceProductSection,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _productCtrl,
                  decoration:
                      InputDecoration(labelText: l10n.serviceProductName),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _serialCtrl,
                  decoration: InputDecoration(labelText: l10n.serviceSerial),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _issueCtrl,
                  decoration: InputDecoration(labelText: l10n.serviceIssue),
                  minLines: 2,
                  maxLines: 4,
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _uploading ? null : _pickAttachments,
                  icon: _uploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.attach_file),
                  label: Text(
                    _attachmentRequired
                        ? 'Đính kèm * (${_attachments.length})'
                        : 'Đính kèm tùy chọn (${_attachments.length})',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Ghi chú',
            titleTrailing: IconButton(
              tooltip: 'Ẩn bàn phím',
              visualDensity: VisualDensity.compact,
              onPressed: dismissAppKeyboard,
              icon: const Icon(Icons.keyboard_hide_outlined, size: 20),
            ),
            child: TextField(
              controller: _customerNoteCtrl,
              decoration: const InputDecoration(
                hintText: 'Ghi chú nội bộ — hiện trên danh sách phiếu',
              ),
              minLines: 2,
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              onTapOutside: dismissKeyboardOnTapOutside,
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Nhân viên quản lý',
            child: _loadingUsers
                ? const LinearProgressIndicator()
                : TsDropdownFieldNullable<String>(
                    value: _managerUserId,
                    items: userIds,
                    itemLabel: (id) =>
                        id == null ? '—' : (nameOf[id] ?? id),
                    onChanged: (v) => setState(() => _managerUserId = v),
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: l10n.serviceDirection,
            child: _ticketType == 'repair'
                ? ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.build_outlined),
                    title: Text(ticketTypeLabel('repair')),
                    subtitle:
                        const Text('Yêu cầu sửa chữa — một hướng duy nhất'),
                  )
                : Row(
                    children: [
                      for (final t in supportTicketTypes)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: InkWell(
                              onTap: () => setState(() => _ticketType = t),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: _ticketType == t
                                        ? Theme.of(context).colorScheme.primary
                                        : Colors.grey.shade300,
                                    width: _ticketType == t ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Icon(
                                      t == 'online'
                                          ? Icons.headset_mic_outlined
                                          : t == 'onsite'
                                              ? Icons.home_outlined
                                              : Icons.more_horiz,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      ticketTypeLabel(t),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: l10n.serviceFeeAppointment,
            child: Column(
              children: [
                FeeField(
                  isFree: _isFree,
                  feeAmount: _feeAmount,
                  onFreeChanged: (v) => setState(() => _isFree = v),
                  onFeeChanged: (v) => setState(() => _feeAmount = v),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.serviceAppointmentDate),
                  subtitle: Text(yyyyMmDd(_appointmentDate)),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: _pickDate,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.serviceAppointmentSlot),
                  subtitle: Text(_appointmentTime),
                  trailing: const Icon(Icons.access_time),
                  onTap: () async {
                    final picked = await pickAppointmentTimeOfDay(
                      context,
                      initial: parseAppointmentTimeOfDay(_appointmentTime),
                    );
                    if (picked != null) {
                      setState(
                        () => _appointmentTime =
                            formatAppointmentTimeOfDay(picked),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _submitting ? null : () => _submit(l10n),
            child: _submitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.serviceRequestCreate),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
