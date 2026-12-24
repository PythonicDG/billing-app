import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:printing/printing.dart';
import '../billing_provider.dart';
import '../product_provider.dart';
import '../dashboard_provider.dart';
import '../widgets/app_drawer.dart';

class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});

  @override
  _LedgerScreenState createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  final _searchController = TextEditingController();
  final _ledgerScrollController = ScrollController();
  List<Customer> _customers = [];
  bool _isLoadingCustomers = false;
  Customer? _selectedCustomer;
  bool _isAllTransactionsMode = false;
  Map<String, dynamic>? _selectedLedger;
  List<dynamic> _allBills = [];
  bool _isLoadingLedger = false;
  bool _isFetchingMoreLedger = false;
  int _ledgerPage = 1;
  bool _hasMoreLedger = true;
  Timer? _debounce;

  // Filter and Sorting State
  String _filterOption = 'ALL'; // 'ALL' or 'OUTSTANDING'
  String _invoiceFilter = 'ALL'; // 'ALL' or 'UNPAID_PARTIAL'
  String _invoiceSort = 'NEWEST'; // 'NEWEST', 'OLDEST', 'HIGHEST_OUTSTANDING'
  
  // Expanded invoice tracking
  String? _expandedInvoiceNumber;

  final currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs.');

  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _fetchCustomers();
    _ledgerScrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_ledgerScrollController.position.pixels >= _ledgerScrollController.position.maxScrollExtent - 200) {
      if (!_isFetchingMoreLedger && _hasMoreLedger && (_selectedCustomer != null || _isAllTransactionsMode)) {
        _fetchMoreLedger();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Customer) {
        _selectCustomer(args);
      }
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _ledgerScrollController.dispose();
    super.dispose();
  }

  void _fetchCustomers([String query = '']) {
    setState(() {
      _isLoadingCustomers = true;
    });
    Provider.of<BillingProvider>(context, listen: false)
        .searchCustomers(query)
        .then((list) {
      setState(() {
        _customers = list;
        _isLoadingCustomers = false;
        
        if (_selectedCustomer != null) {
          try {
            _selectedCustomer = list.firstWhere((c) => c.id == _selectedCustomer!.id);
          } catch (e) {
          }
        }
      });
    });
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _fetchCustomers(query);
    });
  }

  void _selectAllTransactions() {
    setState(() {
      _isAllTransactionsMode = true;
      _selectedCustomer = null;
      _isLoadingLedger = true;
      _selectedLedger = null;
      _allBills = [];
      _ledgerPage = 1;
      _hasMoreLedger = true;
      _expandedInvoiceNumber = null;
    });
    Provider.of<BillingProvider>(context, listen: false)
        .getAllTransactions(page: 1)
        .then((ledger) {
      setState(() {
        if (ledger != null) {
          _selectedLedger = ledger;
          _allBills = ledger['bills'] as List? ?? [];
          _hasMoreLedger = ledger['next'] != null;
        }
        _isLoadingLedger = false;
      });
    });
  }

  void _selectCustomer(Customer customer) {
    setState(() {
      _selectedCustomer = customer;
      _isAllTransactionsMode = false;
      _isLoadingLedger = true;
      _selectedLedger = null;
      _allBills = [];
      _ledgerPage = 1;
      _hasMoreLedger = true;
      _expandedInvoiceNumber = null;
    });
    Provider.of<BillingProvider>(context, listen: false)
        .getCustomerLedger(customer.id, page: 1)
        .then((ledger) {
      setState(() {
        if (ledger != null) {
          _selectedLedger = ledger;
          _allBills = ledger['bills'] as List? ?? [];
          _hasMoreLedger = ledger['next'] != null;
        }
        _isLoadingLedger = false;
      });
    });
  }

  void _fetchMoreLedger() {
    if ((_selectedCustomer == null && !_isAllTransactionsMode) || _isFetchingMoreLedger || !_hasMoreLedger) return;

    setState(() {
      _isFetchingMoreLedger = true;
    });

    final Future<Map<String, dynamic>?> fetchFuture = _isAllTransactionsMode
        ? Provider.of<BillingProvider>(context, listen: false).getAllTransactions(page: _ledgerPage + 1)
        : Provider.of<BillingProvider>(context, listen: false).getCustomerLedger(_selectedCustomer!.id, page: _ledgerPage + 1);

    fetchFuture.then((ledger) {
      setState(() {
        if (ledger != null) {
          _ledgerPage++;
          final newBills = ledger['bills'] as List? ?? [];
          _allBills.addAll(newBills);
          _hasMoreLedger = ledger['next'] != null;
          _selectedLedger = ledger;
        } else {
          _hasMoreLedger = false;
        }
        _isFetchingMoreLedger = false;
      });
    });
  }

  void _sendWhatsAppReminder(Customer customer) async {
    final outstanding = customer.outstandingBalance;
    final message = "Hi ${customer.name}, your outstanding balance at Fataka App is ${currencyFormat.format(outstanding)}. Please settle your pending bills. Thank you!";
    final encodedMessage = Uri.encodeComponent(message);
    String phone = customer.phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.length == 10) phone = "91$phone";
    
    final url = "https://wa.me/$phone?text=$encodedMessage";
    
    if (await canLaunchUrl(Uri.parse(url))) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not launch WhatsApp')),
        );
      }
    }
  }

  void _showBulkPaymentDialog() {
    if (_selectedCustomer == null) return;
    
    final outstanding = double.tryParse(_selectedLedger?['total_outstanding']?.toString() ?? '0.0') ?? 0.0;
    if (outstanding <= 0) {
       ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No outstanding balance to settle.')),
      );
      return;
    }

    final amountController = TextEditingController(text: outstanding.toStringAsFixed(2));
    final notesController = TextEditingController();
    String selectedMode = 'CASH';
    String? amountError;

    // Returns an error message, or null when the entered amount is valid.
    String? validateAmount(String text) {
      final value = text.trim();
      if (value.isEmpty) return 'Enter a payment amount';
      final parsed = double.tryParse(value);
      if (parsed == null || parsed.isNaN || parsed.isInfinite) return 'Enter a valid number';
      final paise = (parsed * 100).round();
      if (paise <= 0) return 'Amount must be greater than 0';
      if (paise > (outstanding * 100).round()) {
        return 'Amount cannot exceed the outstanding balance (${outstanding.toStringAsFixed(2)})';
      }
      return null;
    }

    showDialog(
      context: context,
      builder: (context) {
        return CallbackShortcuts(
          bindings: {
            SingleActivator(LogicalKeyboardKey.escape): () {
              Navigator.pop(context);
            },
          },
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                title: Row(
                  children: [
                    const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF2563EB)),
                    const SizedBox(width: 8),
                    const Text(
                      'Record Bulk Payment',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total Outstanding: \${currencyFormat.format(outstanding)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFEF4444), fontSize: 14),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                        ],
                        onChanged: (value) {
                          if (amountError != null) {
                            setDialogState(() => amountError = validateAmount(value));
                          }
                        },
                        decoration: InputDecoration(
                          labelText: 'Payment Amount',
                          prefixText: 'Rs. ',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          helperText: 'This amount will be applied to the oldest bills first.',
                          errorText: amountError,
                          errorMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('Payment Mode', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569))),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => setDialogState(() => selectedMode = 'CASH'),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: selectedMode == 'CASH' ? const Color(0xFFEFF6FF) : Colors.white,
                                  border: Border.all(color: selectedMode == 'CASH' ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0)),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.money, color: selectedMode == 'CASH' ? const Color(0xFF2563EB) : const Color(0xFF64748B), size: 18),
                                    const SizedBox(width: 6),
                                    Text(
                                      'CASH',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: selectedMode == 'CASH' ? const Color(0xFF2563EB) : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: InkWell(
                              onTap: () => setDialogState(() => selectedMode = 'UPI'),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: selectedMode == 'UPI' ? const Color(0xFFEFF6FF) : Colors.white,
                                  border: Border.all(color: selectedMode == 'UPI' ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0)),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.qr_code, color: selectedMode == 'UPI' ? const Color(0xFF2563EB) : const Color(0xFF64748B), size: 18),
                                    const SizedBox(width: 6),
                                    Text(
                                      'UPI',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: selectedMode == 'UPI' ? const Color(0xFF2563EB) : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: notesController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'Notes (Optional)',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('CANCEL', style: TextStyle(color: Color(0xFF64748B))),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F2C59),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      minimumSize: const Size(120, 40),
                    ),
                    onPressed: () {
                      final error = validateAmount(amountController.text);
                      if (error != null) {
                        setDialogState(() => amountError = error);
                        return;
                      }
                      if (selectedMode != 'CASH' && selectedMode != 'UPI') {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Select a valid payment mode')),
                        );
                        return;
                      }
                      final amount = double.parse(amountController.text.trim());
                      Navigator.pop(context);
                      setState(() {
                        _isLoadingLedger = true;
                      });
                      Provider.of<BillingProvider>(context, listen: false)
                          .recordBulkPayment(_selectedCustomer!.id, amount, selectedMode, notesController.text)
                          .then((success) {
                        if (!mounted) return;
                        if (success) {
                          Provider.of<DashboardProvider>(context, listen: false).refreshAll();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Bulk payment recorded successfully')),
                          );
                          
                          _fetchCustomers(_searchController.text);
                          
                          if (_selectedCustomer != null) {
                            _selectCustomer(_selectedCustomer!);
                          }
                        } else {
                          setState(() {
                            _isLoadingLedger = false;
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Failed to record bulk payment')),
                          );
                        }
                      });
                    },
                    child: const Text('RECORD PAYMENT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  void _showRecordPaymentDialog(Map<String, dynamic> bill) {
    final outstanding = double.tryParse(bill['outstanding'].toString()) ?? 0.0;
    final amountController = TextEditingController(text: outstanding.toStringAsFixed(2));
    final notesController = TextEditingController();
    String selectedMode = 'CASH';

    showDialog(
      context: context,
      builder: (context) {
        return CallbackShortcuts(
          bindings: {
            SingleActivator(LogicalKeyboardKey.escape): () {
              Navigator.pop(context);
            },
          },
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              const buttonText = 'RECORD';

              return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              title: Row(
                children: [
                  const Icon(Icons.payment_outlined, color: Color(0xFF2563EB)),
                  const SizedBox(width: 8),
                  Text(
                    'Record Payment - ${bill['invoice_number']}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Outstanding Balance: ${currencyFormat.format(outstanding)}',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFEF4444), fontSize: 14),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (val) {
                        setDialogState(() {});
                      },
                      decoration: InputDecoration(
                        labelText: 'Payment Amount',
                        prefixText: 'Rs. ',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Payment Mode', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569))),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setDialogState(() => selectedMode = 'CASH'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: selectedMode == 'CASH' ? const Color(0xFFEFF6FF) : Colors.white,
                                border: Border.all(color: selectedMode == 'CASH' ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0)),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.money, color: selectedMode == 'CASH' ? const Color(0xFF2563EB) : const Color(0xFF64748B), size: 18),
                                  const SizedBox(width: 6),
                                  Text(
                                    'CASH',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: selectedMode == 'CASH' ? const Color(0xFF2563EB) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            onTap: () => setDialogState(() => selectedMode = 'UPI'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: selectedMode == 'UPI' ? const Color(0xFFEFF6FF) : Colors.white,
                                border: Border.all(color: selectedMode == 'UPI' ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0)),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.qr_code, color: selectedMode == 'UPI' ? const Color(0xFF2563EB) : const Color(0xFF64748B), size: 18),
                                  const SizedBox(width: 6),
                                  Text(
                                    'UPI',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: selectedMode == 'UPI' ? const Color(0xFF2563EB) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: notesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Notes (Optional)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('CANCEL', style: TextStyle(color: Color(0xFF64748B))),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F2C59),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    minimumSize: const Size(120, 40),
                  ),
                  onPressed: () {
                    final amount = double.tryParse(amountController.text) ?? 0.0;
                    if (amount <= 0 || amount > outstanding) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Invalid payment amount')),
                      );
                      return;
                    }
                    Navigator.pop(context);
                    setState(() {
                      _isLoadingLedger = true;
                    });
                    Provider.of<BillingProvider>(context, listen: false)
                        .recordPayment(bill['id'], amount, selectedMode, notesController.text)
                        .then((success) {
                      if (success) {
                        Provider.of<DashboardProvider>(context, listen: false).refreshAll();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Payment recorded successfully')),
                        );
                        
                        _fetchCustomers(_searchController.text);
                        
                        if (_selectedCustomer != null) {
                          _selectCustomer(_selectedCustomer!);
                        }
                      } else {
                        setState(() {
                          _isLoadingLedger = false;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Failed to record payment')),
                        );
                      }
                    });
                  },
                  child: Text(buttonText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        ),
      );
    },
  );
}

  Widget _buildCustomerList() {
    final List<Customer> filteredCustomers = _customers.where((c) {
      if (_filterOption == 'OUTSTANDING') {
        return c.outstandingBalance > 0;
      }
      return true;
    }).toList();

    final outstanding = filteredCustomers.where((c) => c.outstandingBalance > 0).toList();
    final settled = filteredCustomers.where((c) => c.outstandingBalance == 0).toList();

    outstanding.sort((a, b) => b.outstandingBalance.compareTo(a.outstandingBalance));
    settled.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Container(
      color: const Color(0xFFF8FAFC),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16.0),
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Color(0x0A000000),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search customer...',
                    hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF2563EB), size: 20),
                    filled: true,
                    fillColor: const Color(0xFFF1F5F9),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _buildFilterToggle('ALL', 'All Customers'),
                      _buildFilterToggle('OUTSTANDING', 'Outstanding'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          Expanded(
            child: _isLoadingCustomers
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF2563EB), strokeWidth: 3))
                : ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          _buildAllTransactionsTile(),
                          const SizedBox(height: 8),
                          if (outstanding.isNotEmpty) ...[
                             _buildSectionHeader('DUE NOW', Icons.priority_high_rounded, const Color(0xFFEF4444)),
                             ...outstanding.map((c) => _buildCustomerTile(c)),
                          ],
                          if (settled.isNotEmpty && _filterOption == 'ALL') ...[
                             const SizedBox(height: 16),
                             _buildSectionHeader('FULLY SETTLED', Icons.check_circle_rounded, const Color(0xFF10B981)),
                             ...settled.map((c) => _buildCustomerTile(c)),
                          ],
                          if (filteredCustomers.isEmpty && outstanding.isEmpty && settled.isEmpty)
                            _buildEmptyState(),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterToggle(String option, String label) {
    final isSelected = _filterOption == option;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _filterOption = option),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected
                ? [
                    const BoxShadow(
                      color: Color(0x0F000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    )
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Divider(color: color.withOpacity(0.15), thickness: 1)),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.person_search_rounded, size: 48, color: const Color(0xFFCBD5E1)),
          const SizedBox(height: 16),
          const Text(
            'No customers found',
            style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerTile(Customer customer) {
    final isSelected = _selectedCustomer?.id == customer.id;
    final isOutstanding = customer.outstandingBalance > 0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFEFF6FF) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? const Color(0xFFBFDBFE) : Colors.transparent,
          width: 1,
        ),
        boxShadow: isSelected
            ? null
            : [
                const BoxShadow(
                  color: Color(0x05000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: () => _selectCustomer(customer),
        leading: Stack(
          children: [
            CircleAvatar(
              backgroundColor: isOutstanding 
                  ? const Color(0xFFFEE2E2) 
                  : (isSelected ? const Color(0xFF2563EB) : const Color(0xFFF1F5F9)),
              radius: 20,
              child: Text(
                customer.name.substring(0, 1).toUpperCase(),
                style: TextStyle(
                  color: isOutstanding 
                      ? const Color(0xFFEF4444) 
                      : (isSelected ? Colors.white : const Color(0xFF475569)),
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
            if (!isOutstanding)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 14),
                ),
              ),
          ],
        ),
        title: Text(
          customer.name,
          style: TextStyle(
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            fontSize: 14,
            color: const Color(0xFF0F172A),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          customer.phone,
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (isOutstanding) ...[
              Text(
                currencyFormat.format(customer.outstandingBalance),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFEF4444),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildQuickAction(
                    icon: Icons.message_rounded,
                    color: const Color(0xFF25D366),
                    onTap: () => _sendWhatsAppReminder(customer),
                    tooltip: 'Send Reminder',
                  ),
                  const SizedBox(width: 10),
                  _buildQuickAction(
                    icon: Icons.add_card_rounded,
                    color: const Color(0xFF2563EB),
                    onTap: () {
                      _selectCustomer(customer);
                      Future.delayed(const Duration(milliseconds: 300), () {
                        _showBulkPaymentDialog();
                      });
                    },
                    tooltip: 'Record Payment',
                  ),
                ],
              ),
            ] else
               const Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAction({required IconData icon, required Color color, required VoidCallback onTap, required String tooltip}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withOpacity(0.1)),
        ),
        child: Icon(icon, size: 13, color: color),
      ),
    );
  }

  Widget _buildAllTransactionsTile() {
    final isSelected = _isAllTransactionsMode;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFEFF6FF) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? const Color(0xFFBFDBFE) : const Color(0xFFE2E8F0),
          width: 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: _selectAllTransactions,
        leading: CircleAvatar(
          backgroundColor: isSelected ? const Color(0xFF2563EB) : const Color(0xFFF1F5F9),
          radius: 20,
          child: Icon(
            Icons.receipt_long_rounded,
            color: isSelected ? Colors.white : const Color(0xFF475569),
            size: 20,
          ),
        ),
        title: Text(
          'ALL TRANSACTIONS',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF0F172A),
            letterSpacing: 0.5,
          ),
        ),
        subtitle: const Text(
          'View all bills from all customers',
          style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
        ),
        trailing: Icon(
          Icons.arrow_forward_ios_rounded,
          size: 14,
          color: isSelected ? const Color(0xFF2563EB) : const Color(0xFFCBD5E1),
        ),
      ),
    );
  }

  Widget _buildLedgerDetail() {
    if (_selectedCustomer == null && !_isAllTransactionsMode) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long_outlined, size: 64, color: Color(0xFF94A3B8)),
            SizedBox(height: 16),
            Text(
              'Select a Customer or \"All Transactions\" to view ledger details',
              style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    if (_isLoadingLedger) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF2563EB)));
    }

    if (_selectedLedger == null) {
      return const Center(child: Text('Failed to load transaction information.', style: TextStyle(color: Color(0xFFEF4444))));
    }

    final bills = _allBills;
    
    double totalBilled = 0.0;
    double totalPaid = 0.0;
    double calculatedOutstanding = double.tryParse(_selectedLedger?['total_outstanding']?.toString() ?? '0.0') ?? 0.0;
    
    for (var bill in bills) {
      totalBilled += double.tryParse(bill['total'].toString()) ?? 0.0;
      totalPaid += double.tryParse(bill['paid'].toString()) ?? 0.0;
    }

    final List<dynamic> filteredBills = bills.where((bill) {
      final outstandingVal = double.tryParse(bill['outstanding'].toString()) ?? 0.0;
      if (_invoiceFilter == 'UNPAID_PARTIAL') {
        return outstandingVal > 0;
      }
      return true;
    }).toList();

    filteredBills.sort((a, b) {
      if (_invoiceSort == 'NEWEST') {
        return DateTime.parse(b['date']).compareTo(DateTime.parse(a['date']));
      } else if (_invoiceSort == 'OLDEST') {
        return DateTime.parse(a['date']).compareTo(DateTime.parse(b['date']));
      } else if (_invoiceSort == 'HIGHEST_OUTSTANDING') {
        final outstandingA = double.tryParse(a['outstanding'].toString()) ?? 0.0;
        final outstandingB = double.tryParse(b['outstanding'].toString()) ?? 0.0;
        return outstandingB.compareTo(outstandingA);
      }
      return 0;
    });

    final isMobile = MediaQuery.of(context).size.width < 800;
    final Widget headerCard = Container(
            margin: EdgeInsets.all(isMobile ? 12 : 16),
            padding: isMobile ? const EdgeInsets.all(14) : const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                const BoxShadow(
                  color: Color(0x05000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: isMobile ? _buildMobileLedgerHeader(calculatedOutstanding) : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                CircleAvatar(
                  backgroundColor: _isAllTransactionsMode 
                    ? const Color(0xFF2563EB) 
                    : (calculatedOutstanding > 0 ? const Color(0xFFFEE2E2) : const Color(0xFF2563EB)),
                  radius: 24,
                  child: _isAllTransactionsMode
                    ? const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 24)
                    : Text(
                        (_selectedLedger!['customer_name'] as String? ?? 'C').substring(0, 1).toUpperCase(),
                        style: TextStyle(
                          color: (calculatedOutstanding > 0) ? const Color(0xFFEF4444) : Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isAllTransactionsMode ? 'All Transactions (Global)' : (_selectedLedger!['customer_name'] ?? ''),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isAllTransactionsMode 
                          ? 'Showing all bills from across the store' 
                          : 'Phone: ${_selectedLedger!['customer_phone'] ?? ''}',
                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                if (!_isAllTransactionsMode)
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _showStatementPreviewDialog,
                        icon: const Icon(Icons.description_outlined, size: 18, color: Colors.white),
                        label: const Text('STATEMENT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF64748B),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                      ),
                      if (calculatedOutstanding > 0)
                        ElevatedButton.icon(
                          onPressed: _showBulkPaymentDialog,
                          icon: const Icon(Icons.account_balance_wallet_outlined, size: 18, color: Colors.white),
                          label: const Text('RECORD BULK PAYMENT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                        ),
                    ],
                  )
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _showTransactionsPdfExportDialog,
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 18, color: Colors.white),
                        label: const Text('DOWNLOAD PDF REPORT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
    final Widget summaryCard = Container(
            margin: isMobile ? const EdgeInsets.fromLTRB(12, 0, 12, 4) : const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 8),
            padding: EdgeInsets.all(isMobile ? 12 : 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _invoiceFilter = 'ALL'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(isMobile ? 'BILLED' : 'TOTAL BILLED (LOADED)', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8))),
                        const SizedBox(height: 4),
                        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(
                          currencyFormat.format(totalBilled),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        )),
                        if (_invoiceFilter == 'ALL')
                           Container(height: 2, width: 40, color: const Color(0xFF2563EB), margin: const EdgeInsets.only(top: 4)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(isMobile ? 'PAID' : 'TOTAL PAID (LOADED)', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8))),
                      const SizedBox(height: 4),
                      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(
                        currencyFormat.format(totalPaid),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
                      )),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _invoiceFilter = 'UNPAID_PARTIAL'),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: calculatedOutstanding > 0 ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _invoiceFilter == 'UNPAID_PARTIAL' ? const Color(0xFFEF4444) : (calculatedOutstanding > 0 ? const Color(0xFFFCA5A5) : const Color(0xFF86EFAC))),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMobile ? 'DUE' : (_isAllTransactionsMode ? 'REMAINING DUE (LOADED)' : 'TOTAL OUTSTANDING'),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: calculatedOutstanding > 0 ? const Color(0xFFB91C1C) : const Color(0xFF15803D),
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(
                            currencyFormat.format(_isAllTransactionsMode ? (totalBilled - totalPaid) : calculatedOutstanding),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: calculatedOutstanding > 0 ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
                            ),
                          )),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
    final Widget filterBar = Padding(
            padding: EdgeInsets.symmetric(horizontal: isMobile ? 14.0 : 16.0, vertical: isMobile ? 0 : 8.0),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Filter: ', style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                    const SizedBox(width: 4),
                    DropdownButton<String>(
                      value: _invoiceFilter,
                      underline: Container(),
                      style: const TextStyle(fontSize: 12, color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
                      items: const [
                        DropdownMenuItem(value: 'ALL', child: Text('All Bills')),
                        DropdownMenuItem(value: 'UNPAID_PARTIAL', child: Text('Unpaid/Partial')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _invoiceFilter = val);
                      },
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Sort: ', style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                    const SizedBox(width: 4),
                    DropdownButton<String>(
                      value: _invoiceSort,
                      underline: Container(),
                      style: const TextStyle(fontSize: 12, color: Color(0xFF0F172A), fontWeight: FontWeight.w600),
                      items: const [
                        DropdownMenuItem(value: 'NEWEST', child: Text('Newest First')),
                        DropdownMenuItem(value: 'OLDEST', child: Text('Oldest First')),
                        DropdownMenuItem(value: 'HIGHEST_OUTSTANDING', child: Text('Highest Outstanding')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _invoiceSort = val);
                      },
                    ),
                  ],
                ),
              ],
            ),
          );
    final Widget emptyState = Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.receipt_long_outlined, size: 64, color: Color(0xFF94A3B8)),
                        SizedBox(height: 16),
                        Text(
                          'No invoices found',
                          style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
                  );
    final Widget tableHeader = Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Expanded(flex: 3, child: Text('DATE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                            if (_isAllTransactionsMode)
                              const Expanded(flex: 4, child: Text('CUSTOMER', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569))))
                            else
                              const Expanded(flex: 3, child: Text('BILL NUMBER', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                            const Expanded(flex: 3, child: Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                            const Expanded(flex: 3, child: Text('PAID', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                            const Expanded(flex: 3, child: Text('DUE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                            const Expanded(flex: 2, child: Text('STATUS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                            const Expanded(flex: 2, child: Text('ACTION', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF475569)))),
                          ],
                        ),
                      );
    Widget billItemBuilder(BuildContext context, int index) {
                            if (index == filteredBills.length) {
                              return const Padding(
                                padding: EdgeInsets.all(16.0),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            final bill = filteredBills[index];
                            final isExpanded = _expandedInvoiceNumber == bill['invoice_number'];
                            final dateStr = DateFormat('dd MMM yyyy').format(DateTime.parse(bill['date']).toLocal());
                            final total = double.tryParse(bill['total'].toString()) ?? 0.0;
                            final paid = double.tryParse(bill['paid'].toString()) ?? 0.0;
                            final outstanding = double.tryParse(bill['outstanding'].toString()) ?? 0.0;
                            
                            String statusLabel = 'PAID';
                            Color badgeBg = const Color(0xFFDCFCE7);
                            Color badgeText = const Color(0xFF16A34A);
                            if (outstanding > 0) {
                              if (paid > 0) {
                                statusLabel = 'PARTIAL';
                                badgeBg = const Color(0xFFFFEDD5);
                                badgeText = const Color(0xFFF97316);
                              } else {
                                statusLabel = 'UNPAID';
                                badgeBg = const Color(0xFFFEE2E2);
                                badgeText = const Color(0xFFEF4444);
                              }
                            }

                            final payments = bill['payments'] as List? ?? [];
                            final double totalPaidForPayments = double.tryParse(bill['paid'].toString()) ?? 0.0;
                            
                            double recordedPaymentsSum = 0.0;
                            for (var p in payments) {
                              recordedPaymentsSum += double.tryParse(p['amount']?.toString() ?? '0.0') ?? 0.0;
                            }
                            
                            final double initialPaid = totalPaidForPayments - recordedPaymentsSum;
                            
                            final List<Map<String, dynamic>> unifiedPayments = [];
                            if (initialPaid > 0.01) {
                              unifiedPayments.add({
                                'payment_date': bill['date'],
                                'amount': initialPaid,
                                'mode': bill['payment_method']?.toString().toUpperCase() ?? 'CASH',
                                'notes': 'Paid at invoice creation',
                              });
                            }
                            for (var p in payments) {
                              unifiedPayments.add({
                                'payment_date': p['payment_date'],
                                'amount': double.tryParse(p['amount']?.toString() ?? '0.0') ?? 0.0,
                                'mode': p['mode']?.toString().toUpperCase() ?? 'CASH',
                                'notes': p['notes']?.toString() ?? '',
                              });
                            }

                            return Container(
                              margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isExpanded ? const Color(0xFFBFDBFE) : const Color(0xFFE2E8F0),
                                  width: 1,
                                ),
                                boxShadow: [
                                  const BoxShadow(
                                    color: Color(0x05000000),
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Column(
                                  children: [
                                    InkWell(
                                      onTap: () {
                                        setState(() {
                                          _expandedInvoiceNumber = isExpanded ? null : bill['invoice_number'];
                                        });
                                      },
                                      child: Padding(
                                        padding: isMobile ? const EdgeInsets.fromLTRB(14, 12, 4, 12) : const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                                        child: isMobile ? _buildMobileBillSummary(bill, dateStr, total, paid, outstanding, statusLabel, badgeBg, badgeText, isExpanded) : Row(
                                          children: [
                                            Expanded(flex: 3, child: Text(dateStr, style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)))),
                                            if (_isAllTransactionsMode)
                                              Expanded(
                                                flex: 4, 
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(bill['customer_name']?.toString() ?? 'Guest', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
                                                    Text(bill['invoice_number'].toString(), style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                                                  ],
                                                )
                                              )
                                            else
                                              Expanded(flex: 3, child: Text(bill['invoice_number'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)))),
                                            
                                            Expanded(flex: 3, child: Text(currencyFormat.format(total), style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)))),
                                            Expanded(flex: 3, child: Text(currencyFormat.format(paid), style: const TextStyle(fontSize: 13, color: Color(0xFF16A34A)))),
                                            Expanded(
                                              flex: 3,
                                              child: Text(
                                                currencyFormat.format(outstanding),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                  color: outstanding > 0 ? const Color(0xFFEF4444) : const Color(0xFF16A34A),
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              flex: 2,
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: Container(
                                                  width: 80,
                                                  height: 24,
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                    color: badgeBg,
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: Text(
                                                    statusLabel,
                                                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeText),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              flex: 2,
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: GestureDetector(
                                                  onTap: () {},
                                                  child: _buildBillActionsMenu(bill),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    
                                    if (isExpanded)
                                      Container(
                                        padding: const EdgeInsets.all(16),
                                        color: const Color(0xFFF1F5F9).withOpacity(0.5),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                const Text(
                                                  'PAYMENT HISTORY',
                                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                                ),
                                                if (outstanding > 0)
                                                  ElevatedButton.icon(
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: const Color(0xFF0F2C59),
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                                    ),
                                                    onPressed: () => _showRecordPaymentDialog(bill),
                                                    icon: const Icon(Icons.add, size: 14, color: Colors.white),
                                                    label: const Text(
                                                      'Add Payment',
                                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            if (unifiedPayments.isEmpty)
                                              const Padding(
                                                padding: EdgeInsets.symmetric(vertical: 8.0),
                                                child: Text('No payments recorded for this invoice.', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                                              )
                                            else
                                              isMobile ? _buildMobilePaymentList(unifiedPayments) : Table(
                                                border: TableBorder.all(color: const Color(0xFFE2E8F0), width: 1, borderRadius: BorderRadius.circular(6)),
                                                columnWidths: const {
                                                  0: FlexColumnWidth(3),
                                                  1: FlexColumnWidth(3),
                                                  2: FlexColumnWidth(2),
                                                  3: FlexColumnWidth(4),
                                                },
                                                children: [
                                                  TableRow(
                                                    decoration: const BoxDecoration(color: Color(0xFFE2E8F0)),
                                                    children: const [
                                                      Padding(padding: EdgeInsets.all(8.0), child: Text('DATE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569)))),
                                                      Padding(padding: EdgeInsets.all(8.0), child: Text('AMOUNT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569)))),
                                                      Padding(padding: EdgeInsets.all(8.0), child: Text('MODE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569)))),
                                                      Padding(padding: EdgeInsets.all(8.0), child: Text('NOTES', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569)))),
                                                    ],
                                                  ),
                                                  ...unifiedPayments.map((p) {
                                                    final paymentDateRaw = p['payment_date'];
                                                     final paymentDateTime = paymentDateRaw != null
                                                        ? (DateTime.tryParse(paymentDateRaw.toString())?.toLocal() ?? DateTime.now())
                                                        : DateTime.now();
                                                    final pDateStr = DateFormat('dd MMM yyyy HH:mm').format(paymentDateTime);
                                                    final pAmt = double.tryParse(p['amount'].toString()) ?? 0.0;
                                                    return TableRow(
                                                      children: [
                                                        Padding(padding: const EdgeInsets.all(8.0), child: Text(pDateStr, style: const TextStyle(fontSize: 11))),
                                                        Padding(padding: const EdgeInsets.all(8.0), child: Text(currencyFormat.format(pAmt), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)))),
                                                        Padding(padding: const EdgeInsets.all(8.0), child: Text(p['mode'].toString(), style: const TextStyle(fontSize: 11))),
                                                        Padding(padding: const EdgeInsets.all(8.0), child: Text(p['notes'].toString(), style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)))),
                                                      ],
                                                    );
                                                  })
                                                ],
                                              ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
    }

    if (isMobile) {
      return Container(
        color: const Color(0xFFF8FAFC),
        child: ListView.builder(
          controller: _ledgerScrollController,
          padding: const EdgeInsets.only(bottom: 24),
          itemCount: 1 + (filteredBills.isEmpty ? 1 : filteredBills.length + (_hasMoreLedger ? 1 : 0)),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [headerCard, summaryCard, filterBar],
              );
            }
            if (filteredBills.isEmpty) {
              return Padding(padding: const EdgeInsets.only(top: 48), child: emptyState);
            }
            return billItemBuilder(context, index - 1);
          },
        ),
      );
    }

    return Container(
      color: const Color(0xFFF8FAFC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          headerCard,
          summaryCard,
          filterBar,
          Expanded(
            child: filteredBills.isEmpty
                ? emptyState
                : Column(
                    children: [
                      tableHeader,
                      Expanded(
                        child: ListView.builder(
                          controller: _ledgerScrollController,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: filteredBills.length + (_hasMoreLedger ? 1 : 0),
                          itemBuilder: billItemBuilder,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ---------- Mobile ledger helpers ----------
  Widget _buildMobileLedgerHeader(double calculatedOutstanding) {
    final name = _isAllTransactionsMode
        ? 'All Transactions'
        : (_selectedLedger!['customer_name']?.toString() ?? '');
    final subtitle = _isAllTransactionsMode
        ? 'All bills across the store'
        : 'Phone: ${_selectedLedger!['customer_phone'] ?? ''}';
    final buttonStyle = ElevatedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      elevation: 0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: _isAllTransactionsMode
                  ? const Color(0xFF2563EB)
                  : (calculatedOutstanding > 0 ? const Color(0xFFFEE2E2) : const Color(0xFF2563EB)),
              child: _isAllTransactionsMode
                  ? const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 20)
                  : Text(
                      name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'C',
                      style: TextStyle(
                        color: calculatedOutstanding > 0 ? const Color(0xFFEF4444) : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (!_isAllTransactionsMode)
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _showStatementPreviewDialog,
                  icon: const Icon(Icons.description_outlined, size: 16, color: Colors.white),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('STATEMENT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                  style: buttonStyle.copyWith(backgroundColor: WidgetStateProperty.all(const Color(0xFF64748B))),
                ),
              ),
              if (calculatedOutstanding > 0) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _showBulkPaymentDialog,
                    icon: const Icon(Icons.account_balance_wallet_outlined, size: 16, color: Colors.white),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('BULK PAYMENT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                    style: buttonStyle.copyWith(backgroundColor: WidgetStateProperty.all(const Color(0xFF2563EB))),
                  ),
                ),
              ],
            ],
          )
        else
          ElevatedButton.icon(
            onPressed: _showTransactionsPdfExportDialog,
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 16, color: Colors.white),
            label: const Text('DOWNLOAD PDF REPORT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
            style: buttonStyle.copyWith(backgroundColor: WidgetStateProperty.all(const Color(0xFF2563EB))),
          ),
      ],
    );
  }

  Widget _buildMobileBillSummary(dynamic bill, String dateStr, double total, double paid, double outstanding,
      String statusLabel, Color badgeBg, Color badgeText, bool isExpanded) {
    final title = _isAllTransactionsMode
        ? (bill['customer_name']?.toString() ?? 'Guest')
        : bill['invoice_number'].toString();
    final subtitle = _isAllTransactionsMode ? '${bill['invoice_number']}  •  $dateStr' : dateStr;

    Widget amount(String label, double value, Color color) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8), letterSpacing: 0.4)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(currencyFormat.format(value), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: color)),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(10)),
              child: Text(statusLabel, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeText)),
            ),
            _buildBillActionsMenu(bill),
          ],
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Row(
            children: [
              Expanded(child: amount('TOTAL', total, const Color(0xFF0F172A))),
              Expanded(child: amount('PAID', paid, const Color(0xFF16A34A))),
              Expanded(
                child: amount('DUE', outstanding, outstanding > 0 ? const Color(0xFFEF4444) : const Color(0xFF16A34A)),
              ),
              Icon(isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: const Color(0xFF94A3B8)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobilePaymentList(List<Map<String, dynamic>> payments) {
    return Column(
      children: payments.map((p) {
        final raw = p['payment_date'];
        final dt = raw != null ? (DateTime.tryParse(raw.toString())?.toLocal() ?? DateTime.now()) : DateTime.now();
        final amt = double.tryParse(p['amount'].toString()) ?? 0.0;
        final notes = p['notes']?.toString() ?? '';
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(DateFormat('dd MMM yyyy, HH:mm').format(dt),
                        style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(4)),
                    child: Text(p['mode'].toString(),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                  ),
                  const SizedBox(width: 10),
                  Text(currencyFormat.format(amt),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF16A34A))),
                ],
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(notes, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildBillActionsMenu(dynamic bill) {
                                                  return PopupMenuButton<String>(
                                                    icon: const Icon(Icons.more_vert_rounded, size: 20, color: Color(0xFF64748B)),
                                                    tooltip: 'Actions',
                                                    onSelected: (value) async {
                                                      final provider = Provider.of<BillingProvider>(context, listen: false);
                                                      final invoiceId = bill['id'].toString();
                                                      if (value == 'view') {
                                                        if (context.mounted) {
                                                          _showPdfPreviewDialog(context, invoiceId, bill['invoice_number'].toString());
                                                        }
                                                      } else if (value == 'download') {
                                                        final url = await provider.getInvoicePdfUrl(invoiceId);
                                                        if (context.mounted) _launchInvoiceUrl(context, url, inApp: false);
                                                      } else if (value == 'print') {
                                                        final url = await provider.getInvoicePrintHtmlUrl(invoiceId);
                                                        if (context.mounted && url != null) {
                                                          final printUrl = '\$url&autoprint=true';
                                                          _launchInvoiceUrl(context, printUrl, inApp: false);
                                                        }
                                                      } else if (value == 'edit') {
                                                        final invoiceData = await provider.getInvoiceDetail(invoiceId);
                                                        if (invoiceData != null && context.mounted) {
                                                          final productProvider = Provider.of<ProductProvider>(context, listen: false);
                                                          
                                                          // Always ensure we have a fresh list of products without any previous search filters
                                                          // to maximize chances of finding the items in the invoice locally (fallback).
                                                          // Our recent backend update now also sends full product data in invoice detail,
                                                          // making this even more robust.
                                                          await productProvider.fetchProductsForBilling(search: '', pageSize: 500);
                                                          
                                                          provider.loadInvoiceIntoCart(invoiceData, productProvider.billingProducts);
                                                          Navigator.pushReplacementNamed(context, '/billing');
                                                        }
                                                      } else if (value == 'delete') {
                                                        if (context.mounted) {
                                                          _showDeleteConfirmationDialog(context, invoiceId, bill['invoice_number'].toString());
                                                        }
                                                      }
                                                    },
                                                    itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                                                      const PopupMenuItem<String>(
                                                        value: 'view',
                                                        height: 36,
                                                        child: Row(
                                                          children: [
                                                            Icon(Icons.visibility_outlined, size: 16, color: Color(0xFF64748B)),
                                                            SizedBox(width: 8),
                                                            Text('View', style: TextStyle(fontSize: 12)),
                                                          ],
                                                        ),
                                                      ),
                                                      const PopupMenuItem<String>(
                                                        value: 'download',
                                                        height: 36,
                                                        child: Row(
                                                          children: [
                                                            Icon(Icons.file_download_outlined, size: 16, color: Color(0xFF64748B)),
                                                            SizedBox(width: 8),
                                                            Text('Download', style: TextStyle(fontSize: 12)),
                                                          ],
                                                        ),
                                                      ),
                                                      const PopupMenuItem<String>(
                                                        value: 'print',
                                                        height: 36,
                                                        child: Row(
                                                          children: [
                                                            Icon(Icons.print_outlined, size: 16, color: Color(0xFF64748B)),
                                                            SizedBox(width: 8),
                                                            Text('Print', style: TextStyle(fontSize: 12)),
                                                          ],
                                                        ),
                                                      ),
                                                      const PopupMenuItem<String>(
                                                        value: 'edit',
                                                        height: 36,
                                                        child: Row(
                                                          children: [
                                                            Icon(Icons.edit_outlined, size: 16, color: Color(0xFF2563EB)),
                                                            SizedBox(width: 8),
                                                            Text('Edit', style: TextStyle(fontSize: 12, color: Color(0xFF2563EB), fontWeight: FontWeight.bold)),
                                                          ],
                                                        ),
                                                      ),
                                                      const PopupMenuDivider(),
                                                      const PopupMenuItem<String>(
                                                        value: 'delete',
                                                        height: 36,
                                                        child: Row(
                                                          children: [
                                                            Icon(Icons.delete_outline, size: 16, color: Color(0xFFEF4444)),
                                                            SizedBox(width: 8),
                                                            Text('Delete', style: TextStyle(fontSize: 12, color: Color(0xFFEF4444), fontWeight: FontWeight.bold)),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  );
  }


  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 800;
    final showMobileDetail = !isWide && (_selectedCustomer != null || _isAllTransactionsMode);

    return Scaffold(
      appBar: AppBar(
        leading: showMobileDetail
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Back to customers',
                onPressed: () => setState(() {
                  _selectedCustomer = null;
                  _isAllTransactionsMode = false;
                  _selectedLedger = null;
                }),
              )
            : null,
        titleSpacing: showMobileDetail ? 0 : null,
        title: Row(
          children: [
            const Icon(Icons.account_balance_outlined, color: Color(0xFF2563EB)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                showMobileDetail ? 'Ledger Details' : (isWide ? 'Outstanding Ledgers' : 'Ledgers'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5, color: Color(0xFF0F172A)),
              ),
            ),
          ],
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      drawer: const AppDrawer(),
      body: isWide
          ? Container(
              color: const Color(0xFFF1F5F9),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Container(
                    width: 320,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: _buildCustomerList(),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                        ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: _buildLedgerDetail(),
                      ),
                    ),
                  ),
                ],
              ),
            )
          : _selectedCustomer == null && !_isAllTransactionsMode
              ? _buildCustomerList()
              : WillPopScope(
                  onWillPop: () async {
                    setState(() {
                      _selectedCustomer = null;
                      _isAllTransactionsMode = false;
                      _selectedLedger = null;
                    });
                    return false;
                  },
                  child: _buildLedgerDetail(),
                ),
    );
  }

  Future<void> _launchInvoiceUrl(BuildContext context, String? url, {bool inApp = false}) async {
    if (url == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error generating link. Please ensure you are logged in.')));
      }
      return;
    }
    
    final uri = Uri.parse(url);
    try {
      final success = await launchUrl(
        uri,
        mode: inApp ? LaunchMode.inAppWebView : LaunchMode.externalApplication,
      );
      if (!success) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open browser. Please check settings.')));
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: \$e')));
      }
    }
  }

  void _showPdfPreviewDialog(BuildContext context, String invoiceId, String invoiceNumber) {
    showDialog(
      context: context,
      builder: (context) {
        final billingProvider = Provider.of<BillingProvider>(context, listen: false);
        return CallbackShortcuts(
          bindings: {
            SingleActivator(LogicalKeyboardKey.escape): () {
              Navigator.pop(context);
            },
          },
          child: Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Container(
            width: 900,
            height: 700,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.picture_as_pdf, color: Color(0xFFEF4444)),
                        const SizedBox(width: 8),
                        Text(
                          'Invoice Preview - \$invoiceNumber',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: PdfPreview(
                    build: (format) async {
                      final bytes = await billingProvider.getInvoicePdfBytes(invoiceId);
                      if (bytes == null) {
                        throw Exception('Failed to load PDF');
                      }
                      return bytes;
                    },
                    allowPrinting: true,
                    allowSharing: false,
                    canChangePageFormat: false,
                    canChangeOrientation: false,
                    canDebug: false,
                    loadingWidget: const Center(
                      child: CircularProgressIndicator(),
                    ),
                    onError: (context, error) {
                      return Center(
                        child: Text(
                          'Error loading PDF: \$error',
                          style: const TextStyle(color: Colors.red),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

  void _showDeleteConfirmationDialog(BuildContext context, String invoiceId, String invoiceNumber) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444)),
              SizedBox(width: 8),
              Text('Confirm Delete', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text('Are you sure you want to delete bill \$invoiceNumber?\\n\\nThis action cannot be undone and will restore the product stock quantities.'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              onPressed: () async {
                final provider = Provider.of<BillingProvider>(context, listen: false);
                Navigator.of(dialogContext).pop();
                
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Row(
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        ),
                        SizedBox(width: 12),
                        Text('Deleting bill...'),
                      ],
                    ),
                    duration: Duration(seconds: 1),
                  ),
                );

                final success = await provider.deleteInvoice(invoiceId);
                
                if (context.mounted) {
                  if (success) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Bill deleted successfully'),
                        backgroundColor: Color(0xFF10B981),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    if (_selectedCustomer != null) {
                      _selectCustomer(_selectedCustomer!);
                      _fetchCustomers(_searchController.text);
                    } else if (_isAllTransactionsMode) {
                      _selectAllTransactions();
                    }
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Failed to delete bill'),
                        backgroundColor: Color(0xFFEF4444),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Delete Bill', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showTransactionsPdfExportDialog() {
    String filterType = 'day'; // 'day', 'range', 'month', 'all'
    DateTime selectedDate = DateTime.now();
    DateTimeRange selectedRange = DateTimeRange(
      start: DateTime(DateTime.now().year, DateTime.now().month, 1),
      end: DateTime.now(),
    );
    int selectedMonth = DateTime.now().month;
    int selectedYear = DateTime.now().year;
    String selectedStatus = 'ALL';

    final List<String> monthNames = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];

    final currentYear = DateTime.now().year;
    final List<int> years = List.generate(7, (i) => currentYear - 3 + i);

    showDialog(
      context: context,
      builder: (context) {
        return CallbackShortcuts(
          bindings: {
            SingleActivator(LogicalKeyboardKey.escape): () {
              Navigator.pop(context);
            },
          },
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                title: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFF2563EB), size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Export Transactions PDF',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A)),
                        ),
                        Text(
                          'Generate Day-wise, Date range, or Month-wise PDF report',
                          style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.normal),
                        ),
                      ],
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 520,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SELECT REPORT TYPE',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 8),
                        // Filter Mode Segment Selector
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              _buildExportTypeTab('day', 'Day-wise', Icons.today_rounded, filterType == 'day', () {
                                setDialogState(() => filterType = 'day');
                              }),
                              _buildExportTypeTab('range', 'Date to Date', Icons.date_range_rounded, filterType == 'range', () {
                                setDialogState(() => filterType = 'range');
                              }),
                              _buildExportTypeTab('month', 'Month-wise', Icons.calendar_month_rounded, filterType == 'month', () {
                                setDialogState(() => filterType = 'month');
                              }),
                              _buildExportTypeTab('all', 'All Time', Icons.all_inclusive_rounded, filterType == 'all', () {
                                setDialogState(() => filterType = 'all');
                              }),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Dynamic Configuration Panel based on active filter
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (filterType == 'day') ...[
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Target Date', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF334155))),
                                    Row(
                                      children: [
                                        _buildDatePresetChip('Today', () {
                                          setDialogState(() => selectedDate = DateTime.now());
                                        }),
                                        const SizedBox(width: 6),
                                        _buildDatePresetChip('Yesterday', () {
                                          setDialogState(() => selectedDate = DateTime.now().subtract(const Duration(days: 1)));
                                        }),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                InkWell(
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      initialDate: selectedDate,
                                      firstDate: DateTime(2020),
                                      lastDate: DateTime(2035),
                                    );
                                    if (picked != null) {
                                      setDialogState(() => selectedDate = picked);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFCBD5E1)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.calendar_today_rounded, size: 18, color: Color(0xFF2563EB)),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            DateFormat('EEEE, dd MMMM yyyy').format(selectedDate),
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                                          ),
                                        ),
                                        const Text('Change', style: TextStyle(color: Color(0xFF2563EB), fontSize: 12, fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                  ),
                                ),
                              ] else if (filterType == 'range') ...[
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Date Range', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF334155))),
                                    Row(
                                      children: [
                                        _buildDatePresetChip('This Month', () {
                                          setDialogState(() {
                                            selectedRange = DateTimeRange(
                                              start: DateTime(DateTime.now().year, DateTime.now().month, 1),
                                              end: DateTime.now(),
                                            );
                                          });
                                        }),
                                        const SizedBox(width: 6),
                                        _buildDatePresetChip('Last 30 Days', () {
                                          setDialogState(() {
                                            selectedRange = DateTimeRange(
                                              start: DateTime.now().subtract(const Duration(days: 30)),
                                              end: DateTime.now(),
                                            );
                                          });
                                        }),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                InkWell(
                                  onTap: () async {
                                    final picked = await showDateRangePicker(
                                      context: context,
                                      initialDateRange: selectedRange,
                                      firstDate: DateTime(2020),
                                      lastDate: DateTime(2035),
                                    );
                                    if (picked != null) {
                                      setDialogState(() => selectedRange = picked);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFCBD5E1)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.date_range_rounded, size: 18, color: Color(0xFF2563EB)),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            '${DateFormat('dd MMM yyyy').format(selectedRange.start)}  —  ${DateFormat('dd MMM yyyy').format(selectedRange.end)}',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                                          ),
                                        ),
                                        const Text('Select Range', style: TextStyle(color: Color(0xFF2563EB), fontSize: 12, fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                  ),
                                ),
                              ] else if (filterType == 'month') ...[
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Select Month & Year', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF334155))),
                                    _buildDatePresetChip('Current Month', () {
                                      setDialogState(() {
                                        selectedMonth = DateTime.now().month;
                                        selectedYear = DateTime.now().year;
                                      });
                                    }),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFCBD5E1)),
                                        ),
                                        child: DropdownButtonHideUnderline(
                                          child: DropdownButton<int>(
                                            value: selectedMonth,
                                            isExpanded: true,
                                            items: List.generate(12, (index) {
                                              return DropdownMenuItem(
                                                value: index + 1,
                                                child: Text(monthNames[index], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                              );
                                            }),
                                            onChanged: (val) {
                                              if (val != null) setDialogState(() => selectedMonth = val);
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      flex: 2,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFCBD5E1)),
                                        ),
                                        child: DropdownButtonHideUnderline(
                                          child: DropdownButton<int>(
                                            value: selectedYear,
                                            isExpanded: true,
                                            items: years.map((y) {
                                              return DropdownMenuItem(
                                                value: y,
                                                child: Text(y.toString(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                              );
                                            }).toList(),
                                            onChanged: (val) {
                                              if (val != null) setDialogState(() => selectedYear = val);
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else if (filterType == 'all') ...[
                                Row(
                                  children: [
                                    const Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 20),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Text(
                                        'All transactions across all dates and customers will be exported into the PDF statement.',
                                        style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Payment Status Filter
                        const Text(
                          'PAYMENT STATUS FILTER',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: Color(0xFF475569)),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: selectedStatus,
                              isExpanded: true,
                              items: const [
                                DropdownMenuItem(value: 'ALL', child: Text('All Transactions (Paid, Partial, Unpaid)')),
                                DropdownMenuItem(value: 'UNPAID_PARTIAL', child: Text('Unpaid & Partial Only (Outstanding)')),
                                DropdownMenuItem(value: 'PAID', child: Text('Fully Paid Only')),
                                DropdownMenuItem(value: 'UNPAID', child: Text('Fully Unpaid Only')),
                              ],
                              onChanged: (val) {
                                if (val != null) setDialogState(() => selectedStatus = val);
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('CANCEL', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final provider = Provider.of<BillingProvider>(context, listen: false);
                      Navigator.pop(context);

                      String? dateParam = filterType == 'day' ? DateFormat('yyyy-MM-dd').format(selectedDate) : null;
                      String? startParam = filterType == 'range' ? DateFormat('yyyy-MM-dd').format(selectedRange.start) : null;
                      String? endParam = filterType == 'range' ? DateFormat('yyyy-MM-dd').format(selectedRange.end) : null;
                      int? monthParam = filterType == 'month' ? selectedMonth : null;
                      int? yearParam = filterType == 'month' ? selectedYear : null;

                      final url = await provider.getAllTransactionsPdfUrl(
                        filterType: filterType,
                        date: dateParam,
                        startDate: startParam,
                        endDate: endParam,
                        month: monthParam,
                        year: yearParam,
                        paymentStatus: selectedStatus,
                      );

                      if (mounted) {
                        _launchInvoiceUrl(context, url, inApp: false);
                      }
                    },
                    icon: const Icon(Icons.file_download_outlined, size: 16, color: Color(0xFF0F172A)),
                    label: const Text('DOWNLOAD PDF', style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);

                      String? dateParam = filterType == 'day' ? DateFormat('yyyy-MM-dd').format(selectedDate) : null;
                      String? startParam = filterType == 'range' ? DateFormat('yyyy-MM-dd').format(selectedRange.start) : null;
                      String? endParam = filterType == 'range' ? DateFormat('yyyy-MM-dd').format(selectedRange.end) : null;
                      int? monthParam = filterType == 'month' ? selectedMonth : null;
                      int? yearParam = filterType == 'month' ? selectedYear : null;

                      String titleSubtitle = 'All Time Report';
                      if (filterType == 'day') {
                        titleSubtitle = 'Day: ${DateFormat('dd MMMM yyyy').format(selectedDate)}';
                      } else if (filterType == 'range') {
                        titleSubtitle = '${DateFormat('dd MMM yyyy').format(selectedRange.start)} to ${DateFormat('dd MMM yyyy').format(selectedRange.end)}';
                      } else if (filterType == 'month') {
                        titleSubtitle = 'Month: ${monthNames[selectedMonth - 1]} $selectedYear';
                      }

                      _showAllTransactionsPdfPreviewDialog(
                        filterType: filterType,
                        date: dateParam,
                        startDate: startParam,
                        endDate: endParam,
                        month: monthParam,
                        year: yearParam,
                        paymentStatus: selectedStatus,
                        titleSubtitle: titleSubtitle,
                      );
                    },
                    icon: const Icon(Icons.visibility_outlined, size: 16, color: Colors.white),
                    label: const Text('PREVIEW & PRINT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildExportTypeTab(String type, String label, IconData icon, bool isSelected, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected
                ? [
                    const BoxShadow(
                      color: Color(0x0F000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    )
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF64748B)),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDatePresetChip(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFBFDBFE)),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
        ),
      ),
    );
  }

  void _showAllTransactionsPdfPreviewDialog({
    required String filterType,
    String? date,
    String? startDate,
    String? endDate,
    int? month,
    int? year,
    String? paymentStatus,
    required String titleSubtitle,
  }) {
    showDialog(
      context: context,
      builder: (context) {
        final billingProvider = Provider.of<BillingProvider>(context, listen: false);
        return CallbackShortcuts(
          bindings: {
            SingleActivator(LogicalKeyboardKey.escape): () {
              Navigator.pop(context);
            },
          },
          child: Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Container(
              width: 950,
              height: 750,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFF2563EB)),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'All Transactions Report Preview',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              Text(
                                titleSubtitle,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: PdfPreview(
                      build: (format) async {
                        final bytes = await billingProvider.getAllTransactionsPdfBytes(
                          filterType: filterType,
                          date: date,
                          startDate: startDate,
                          endDate: endDate,
                          month: month,
                          year: year,
                          paymentStatus: paymentStatus,
                        );
                        if (bytes == null) {
                          throw Exception('Failed to load Transactions PDF report');
                        }
                        return bytes;
                      },
                      allowPrinting: true,
                      allowSharing: true,
                      canChangePageFormat: false,
                      canChangeOrientation: false,
                      canDebug: false,
                      loadingWidget: const Center(
                        child: CircularProgressIndicator(),
                      ),
                      onError: (context, error) {
                        return Center(
                          child: Text(
                            'Error loading PDF: $error',
                            style: const TextStyle(color: Colors.red),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showStatementPreviewDialog() {
    if (_selectedCustomer == null) return;

    showDialog(
      context: context,
      builder: (context) {
        final billingProvider = Provider.of<BillingProvider>(context, listen: false);
        return CallbackShortcuts(
          bindings: {
            SingleActivator(LogicalKeyboardKey.escape): () {
              Navigator.pop(context);
            },
          },
          child: Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Container(
              width: 900,
              height: 700,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.description_outlined, color: Color(0xFF2563EB)),
                          const SizedBox(width: 8),
                          Text(
                            'Statement Preview - ${_selectedCustomer!.name}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: PdfPreview(
                      build: (format) async {
                        final bytes = await billingProvider.getCustomerStatementBytes(_selectedCustomer!.id);
                        if (bytes == null) {
                          throw Exception('Failed to load Statement PDF');
                        }
                        return bytes;
                      },
                      allowPrinting: true,
                      allowSharing: true,
                      canChangePageFormat: false,
                      canChangeOrientation: false,
                      canDebug: false,
                      loadingWidget: const Center(
                        child: CircularProgressIndicator(),
                      ),
                      onError: (context, error) {
                        return Center(
                          child: Text(
                            'Error loading PDF: $error',
                            style: const TextStyle(color: Colors.red),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
