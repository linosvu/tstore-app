import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tstore/core/widgets/app_messenger.dart';
import 'package:tstore/models/sale_order.dart';
import 'package:tstore/providers/address_catalog_provider.dart';
import 'package:tstore/providers/auth_provider.dart';
import 'package:tstore/providers/service_requests_provider.dart';

class ServiceCustomerPhoneField extends StatefulWidget {
  const ServiceCustomerPhoneField({
    super.key,
    required this.phone,
    required this.name,
    required this.address,
    required this.label,
    this.enabled = true,
    this.trailing,
  });

  final TextEditingController phone;
  final TextEditingController name;
  final TextEditingController address;
  final String label;
  final bool enabled;
  final Widget? trailing;

  @override
  State<ServiceCustomerPhoneField> createState() =>
      _ServiceCustomerPhoneFieldState();
}

class _ServiceCustomerPhoneFieldState extends State<ServiceCustomerPhoneField> {
  static final _nonDigits = RegExp(r'\D');
  bool _searching = false;

  String get _digits => widget.phone.text.replaceAll(_nonDigits, '');

  void _notice(String text) {
    AppMessenger.showSnackBar(context, SnackBar(content: Text(text)));
  }

  Future<void> _search() async {
    final digits = _digits;
    if (_searching || !widget.enabled || digits.isEmpty) return;

    final api = context.read<AuthProvider>().api;
    final catalog = context.read<AddressCatalogProvider>();
    FocusScope.of(context).unfocus();
    setState(() => _searching = true);
    try {
      final response = await api.get<Map<String, dynamic>>(
        '/admin/customers/by-phone',
        queryParameters: {'phone': digits},
      );
      if (!mounted || _digits != digits || !widget.enabled) return;
      final customers = (response.data?['items'] as List? ?? const [])
          .map((row) => CustomerPublic.fromJson(row as Map<String, dynamic>))
          .toList();
      if (customers.isEmpty) {
        _notice(
            'Không tìm thấy khách hàng. Bạn có thể nhập thông tin trên phiếu.');
        return;
      }

      if (customers.any((customer) => customer.addresses.isNotEmpty)) {
        await catalog.ensureLoaded();
      }
      if (!mounted || _digits != digits || !widget.enabled) return;

      final matches = <({String name, String address})>[];
      for (final customer in customers) {
        final addresses = customer.addresses
            .map((address) => catalog.formatAddressLine(
                  houseNumber: address.houseNumber,
                  wardId: address.wardId,
                  provinceId: address.provinceId,
                ))
            .where((line) => line.isNotEmpty && line != '—')
            .toSet();
        if (addresses.isEmpty) addresses.add('');
        for (final address in addresses) {
          matches.add((name: customer.name, address: address));
        }
      }

      final incompleteCatalog = (catalog.error != null || catalog.isLoading) &&
          customers.any((customer) => customer.addresses.isNotEmpty);
      final match = matches.length == 1 &&
              !incompleteCatalog &&
              widget.name.text.trim().isEmpty &&
              widget.address.text.trim().isEmpty
          ? matches.single
          : await showDialog<({String name, String address})>(
              context: context,
              builder: (dialogContext) => SimpleDialog(
                title: const Text('Chọn thông tin khách hàng'),
                children: [
                  if (incompleteCatalog)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                          'Vui lòng kiểm tra lại tỉnh và phường trong địa chỉ.'),
                    ),
                  for (final option in matches)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(dialogContext, option),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(option.name),
                        subtitle: Text(option.address.isEmpty
                            ? 'Chưa có địa chỉ'
                            : option.address),
                      ),
                    ),
                ],
              ),
            );
      if (match == null || !mounted || _digits != digits || !widget.enabled) {
        return;
      }
      widget.name.text = _limit(match.name, 255);
      if (match.address.isNotEmpty) {
        widget.address.text = _limit(match.address, 500);
      }
      _notice(match.address.isEmpty
          ? 'Đã điền tên khách. Bạn có thể nhập hoặc sửa địa chỉ.'
          : 'Đã điền tên và địa chỉ. Bạn có thể chỉnh sửa trên phiếu.');
    } catch (error) {
      if (mounted && _digits == digits) {
        _notice(ServiceRequestsProvider.dioMessage(error));
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  String _limit(String text, int limit) {
    if (text.length <= limit) return text;
    final last = text.codeUnitAt(limit - 1);
    return text.substring(
        0, last >= 0xD800 && last <= 0xDBFF ? limit - 1 : limit);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.phone,
      keyboardType: TextInputType.phone,
      enabled: widget.enabled,
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListenableBuilder(
              listenable: widget.phone,
              builder: (context, child) => IconButton(
                tooltip: _searching ? 'Đang tìm khách…' : 'Tìm khách theo SĐT',
                onPressed: widget.enabled && !_searching && _digits.isNotEmpty
                    ? _search
                    : null,
                icon: _searching
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.person_search_outlined),
              ),
            ),
            if (widget.trailing != null) widget.trailing!,
          ],
        ),
      ),
    );
  }
}
