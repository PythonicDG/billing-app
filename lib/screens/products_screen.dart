import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../product_provider.dart';
import '../auth_provider.dart';
import '../widgets/product_form.dart';
import '../widgets/app_drawer.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  _ProductsScreenState createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _searchController = TextEditingController();
  final currencyFormat = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs.');
  String _activeOrdering = '-created_at';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final productProvider = Provider.of<ProductProvider>(context, listen: false);
      productProvider.fetchProducts(pageSize: 12);
      productProvider.fetchCategories();
      productProvider.fetchInventoryAnalytics();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required Color valueColor,
    required Color accentColor,
  }) {
    final bool compact = MediaQuery.of(context).size.width < 600;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 16),
          ),
          SizedBox(width: compact ? 8 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 9 : 10,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: compact ? 14 : 15,
                      fontWeight: FontWeight.bold,
                      color: valueColor,
                    ),
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCards(ProductProvider provider) {
    final analytics = provider.inventoryAnalytics;
    if (analytics == null) return const SizedBox.shrink();

    final totalValue = (analytics['total_inventory_value'] as num?)?.toDouble() ?? 0.0;
    final potentialRevenue = (analytics['potential_revenue'] as num?)?.toDouble() ?? 0.0;
    final lowStockCount = (analytics['low_stock_items'] as num?)?.toInt() ?? 0;
    final outOfStockCount = (analytics['out_of_stock_items'] as num?)?.toInt() ?? 0;

    final bool isMobileView = MediaQuery.of(context).size.width < 600;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: isMobileView ? 10.0 : 16.0, vertical: isMobileView ? 4.0 : 8.0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool isCompact = constraints.maxWidth < 600;
          final int crossAxisCount = constraints.maxWidth < 1000 ? 2 : 4;

          return GridView(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: isCompact ? 8 : 12,
              mainAxisSpacing: isCompact ? 8 : 12,
              mainAxisExtent: isCompact ? 62 : 68,
            ),
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _buildStatCard(
                icon: Icons.account_balance_wallet_outlined,
                iconColor: const Color(0xFF2563EB),
                label: 'TOTAL INV. VALUE',
                value: currencyFormat.format(totalValue),
                valueColor: const Color(0xFF0F172A),
                accentColor: const Color(0xFF2563EB),
              ),
              _buildStatCard(
                icon: Icons.trending_up_outlined,
                iconColor: const Color(0xFF10B981),
                label: 'POTENTIAL REVENUE',
                value: currencyFormat.format(potentialRevenue),
                valueColor: const Color(0xFF059669),
                accentColor: const Color(0xFF10B981),
              ),
              _buildStatCard(
                icon: Icons.warning_amber_outlined,
                iconColor: const Color(0xFFF59E0B),
                label: 'LOW STOCK ITEMS',
                value: lowStockCount.toString(),
                valueColor: const Color(0xFFD97706),
                accentColor: const Color(0xFFF59E0B),
              ),
              _buildStatCard(
                icon: Icons.error_outline,
                iconColor: const Color(0xFFEF4444),
                label: 'OUT OF STOCK',
                value: outOfStockCount.toString(),
                valueColor: const Color(0xFFDC2626),
                accentColor: const Color(0xFFEF4444),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final productProvider = Provider.of<ProductProvider>(context);
    final bool isMobile = MediaQuery.of(context).size.width < 700;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.inventory_2_outlined, color: Color(0xFF2563EB)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                isMobile ? 'Inventory' : 'Inventory Dashboard',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5, color: Color(0xFF0F172A)),
              ),
            ),
          ],
        ),
        actions: isMobile
            ? [
                IconButton(
                  icon: const Icon(Icons.sort_outlined),
                  tooltip: 'Sort Inventory',
                  onPressed: () => _showSortOptions(context, productProvider),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_outlined),
                  tooltip: 'Refresh',
                  onPressed: () {
                    Provider.of<ProductProvider>(context, listen: false).fetchProducts(pageSize: 12);
                    Provider.of<ProductProvider>(context, listen: false).fetchInventoryAnalytics();
                  },
                ),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (v) {
                    if (v == 'export') _handleExport(context, productProvider);
                    if (v == 'bulk') _showBulkUploadDialog(context, productProvider);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'export',
                      child: Row(children: [
                        Icon(Icons.download_outlined, color: Color(0xFF059669), size: 20),
                        SizedBox(width: 10),
                        Text('Export CSV'),
                      ]),
                    ),
                    PopupMenuItem(
                      value: 'bulk',
                      child: Row(children: [
                        Icon(Icons.cloud_upload_outlined, color: Color(0xFF2563EB), size: 20),
                        SizedBox(width: 10),
                        Text('Bulk Upload'),
                      ]),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
              ]
            : [
          IconButton(
            icon: const Icon(Icons.sort_outlined),
            tooltip: 'Sort Inventory',
            onPressed: () {
              _showSortOptions(context, productProvider);
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_outlined),
            tooltip: 'Refresh',
            onPressed: () {
              Provider.of<ProductProvider>(context, listen: false).fetchProducts(pageSize: 12);
              Provider.of<ProductProvider>(context, listen: false).fetchInventoryAnalytics();
            },
          ),
          IconButton(
            icon: const Icon(Icons.download_outlined, color: Color(0xFF059669)),
            tooltip: 'Export Inventory (CSV)',
            onPressed: () => _handleExport(context, productProvider),
          ),
          IconButton(
              icon: const Icon(Icons.cloud_upload_outlined, color: Color(0xFF2563EB)),
              tooltip: 'Bulk Upload',
              onPressed: () {
                _showBulkUploadDialog(context, productProvider);
              },
            ),
            IconButton(
              icon: const Icon(Icons.add_circle_outline, color: Color(0xFF2563EB)),
              tooltip: 'Add Firecracker',
              onPressed: () {
                _showProductForm(context);
              },
            ),
          const SizedBox(width: 8),
              ],
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      drawer: const AppDrawer(),
      body: Padding(
        padding: EdgeInsets.all(isMobile ? 8.0 : 16.0),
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
          child: Column(
            children: [
              // Elegant Search Bar with Inline Add Action
              Padding(
                padding: EdgeInsets.fromLTRB(isMobile ? 10 : 16, isMobile ? 10 : 16, isMobile ? 10 : 16, isMobile ? 6 : 16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        style: const TextStyle(fontSize: 14.5, color: Color(0xFF0F172A)),
                        decoration: InputDecoration(
                          hintText: isMobile ? 'Search products or brand...' : 'Search by product name or brand...',
                          prefixIcon: const Icon(Icons.search_outlined, color: Color(0xFF2563EB)),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_outlined, size: 20, color: Color(0xFF64748B)),
                                  onPressed: () {
                                    _searchController.clear();
                                    productProvider.setSearch('');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: const Color(0xFFF1F5F9),
                          contentPadding: EdgeInsets.symmetric(vertical: isMobile ? 12 : 16, horizontal: isMobile ? 12 : 20),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
                          ),
                        ),
                        onChanged: (value) {
                          if (_debounce?.isActive ?? false) _debounce!.cancel();
                          _debounce = Timer(const Duration(milliseconds: 250), () {
                            productProvider.setSearch(value);
                          });
                        },
                        onSubmitted: (value) {
                          if (_debounce?.isActive ?? false) _debounce!.cancel();
                          productProvider.setSearch(value);
                        },
                      ),
                    ),
                    SizedBox(width: isMobile ? 8 : 12),
                    if (isMobile)
                      SizedBox(
                        height: 46,
                        width: 46,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => _showProductForm(context),
                          child: const Icon(Icons.add, color: Colors.white, size: 22),
                        ),
                      )
                    else
                      SizedBox(
                        height: 52,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => _showProductForm(context),
                          icon: const Icon(Icons.add, color: Colors.white, size: 20),
                          label: const Text(
                            'ADD PRODUCT',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, letterSpacing: 0.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

          
          _buildSummaryCards(productProvider),

          // Filter Chips for one-tap filtering
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isMobile ? 10.0 : 16.0, vertical: isMobile ? 4.0 : 8.0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip(
                    label: 'All Products',
                    icon: Icons.inventory_2_outlined,
                    isActive: productProvider.stockFilter == 'all',
                    onTap: () => productProvider.setStockFilter('all'),
                    color: const Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 8),
                  _buildFilterChip(
                    label: 'Low Stock',
                    icon: Icons.warning_amber_outlined,
                    isActive: productProvider.stockFilter == 'low_stock',
                    onTap: () => productProvider.setStockFilter('low_stock'),
                    color: const Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 8),
                  _buildFilterChip(
                    label: 'Out of Stock',
                    icon: Icons.error_outline,
                    isActive: productProvider.stockFilter == 'out_of_stock',
                    onTap: () => productProvider.setStockFilter('out_of_stock'),
                    color: const Color(0xFFEF4444),
                  ),
                  const SizedBox(width: 8),
                  _buildFilterChip(
                    label: 'Top Sellers',
                    icon: Icons.auto_graph_outlined,
                    isActive: productProvider.stockFilter == 'top_sellers',
                    onTap: () => productProvider.setStockFilter('top_sellers'),
                    color: const Color(0xFF10B981),
                  ),
                ],
              ),
            ),
          ),

          // Inventory Header Summary
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 4.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Total Products: ${productProvider.totalCount}',
                  style: const TextStyle(
                    color: Color(0xFF64748B), // Slate 500
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_searchController.text.isNotEmpty || productProvider.stockFilter != 'all')
                  Text(
                    _searchController.text.isNotEmpty ? 'Search active' : 'Filter: ${productProvider.stockFilter.replaceAll('_', ' ').toUpperCase()}',
                    style: const TextStyle(
                      color: Color(0xFFD97706), // Amber margin/filter
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Main Inventory Grid
          Expanded(
            child: productProvider.isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF2563EB)),
                  )
                : productProvider.products.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.hourglass_empty_outlined,
                              size: 64,
                              color: Color(0xFF94A3B8), // Muted slate 400
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No products found',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF475569).withOpacity(0.8),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Try modifying your search query or seeding new data.',
                              style: TextStyle(
                                fontSize: 13,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      )
                    : (() {
                        final provider = productProvider;
                        final paginatedProducts = provider.products;

                        if (isMobile) {
                          return _buildMobileProductList(paginatedProducts);
                        }
                        return LayoutBuilder(
                          builder: (context, constraints) {
                            final double minWidth = 1000.0;
                            final double tableWidth = constraints.maxWidth > minWidth ? constraints.maxWidth : minWidth;

                            final double prodWidth = tableWidth * 0.19;
                            final double brandWidth = tableWidth * 0.10;
                            final double purchaseWidth = tableWidth * 0.11;
                            final double sellingWidth = tableWidth * 0.11;
                            final double casesWidth = tableWidth * 0.09;
                            final double centCsWidth = tableWidth * 0.10;
                            final double stockWidth = tableWidth * 0.10;
                            final double statusWidth = tableWidth * 0.12;
                            final double actionsWidth = tableWidth * 0.08;

                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: tableWidth,
                                child: Column(
                                  children: [
                                    // Sticky Header Row
                                    DataTable(
                                      columnSpacing: 0,
                                      headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
                                      headingRowHeight: 48,
                                      horizontalMargin: 12,
                                      columns: [
                                        DataColumn(label: SizedBox(width: prodWidth, child: const Text('PRODUCT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                                        DataColumn(label: SizedBox(width: brandWidth, child: const Text('BRAND', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                                        DataColumn(label: SizedBox(width: purchaseWidth, child: const Text('PURCHASE PRICE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                                        DataColumn(label: SizedBox(width: sellingWidth, child: const Text('SELLING PRICE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                                        DataColumn(label: SizedBox(width: centCsWidth, child: const Text('CENT IN PER CS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                                        DataColumn(label: SizedBox(width: stockWidth, child: const Text('TOTAL STOCK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                                        DataColumn(label: SizedBox(width: statusWidth, child: const Text('STOCK STATUS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                                        DataColumn(label: SizedBox(width: actionsWidth, child: const Text('ACTIONS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                                      ],
                                      rows: const [],
                                    ),
                                    
                                    // Scrollable Data Rows
                                    Expanded(
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.vertical,
                                        child: DataTable(
                                          columnSpacing: 0,
                                          headingRowHeight: 0,
                                          dataRowMinHeight: 52,
                                          dataRowMaxHeight: 52,
                                          horizontalMargin: 12,
                                          columns: [
                                            DataColumn(label: SizedBox(width: prodWidth)),
                                            DataColumn(label: SizedBox(width: brandWidth)),
                                            DataColumn(label: SizedBox(width: purchaseWidth)),
                                            DataColumn(label: SizedBox(width: sellingWidth)),
                                            DataColumn(label: SizedBox(width: centCsWidth)),
                                            DataColumn(label: SizedBox(width: stockWidth)),
                                            DataColumn(label: SizedBox(width: statusWidth)),
                                            DataColumn(label: SizedBox(width: actionsWidth)),
                                          ],
                                          rows: paginatedProducts.map((product) {
                                            final isOutOfStock = product.totalStockInCent <= 0;
                                            final isLowStock = product.entryMode == 'piece'
                                                ? (product.stockQuantity > 0 && product.stockQuantity <= product.minStockLevel)
                                                : (product.totalStockInCent > 0 && product.totalStockInCent <= product.minStockLevel);
                                            return DataRow(
                                              color: WidgetStateProperty.resolveWith<Color?>((states) {
                                                if (isOutOfStock) return const Color(0xFFFEF2F2);
                                                if (isLowStock) return const Color(0xFFFFF7ED);
                                                return null;
                                              }),
                                              cells: [
                                                DataCell(SizedBox(width: prodWidth, child: Text(product.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5), overflow: TextOverflow.ellipsis))),
                                                DataCell(
                                                  SizedBox(
                                                    width: brandWidth,
                                                    child: Align(
                                                      alignment: Alignment.centerLeft,
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFF1F5F9),
                                                          borderRadius: BorderRadius.circular(10),
                                                        ),
                                                        child: Text(
                                                          product.brand.toUpperCase(),
                                                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                DataCell(SizedBox(width: purchaseWidth, child: Text(product.formattedPrice(product.purchasePrice), style: const TextStyle(fontSize: 12.5)))),
                                                DataCell(SizedBox(width: sellingWidth, child: Text(product.formattedPrice(product.sellingPrice), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF2563EB))))),
                                                DataCell(SizedBox(width: centCsWidth, child: Text(product.entryMode == 'cent' ? '${product.centInPerCs} cent/cs' : '${(product.centInPerCs * 10).toInt()} pieces/cs', style: const TextStyle(fontSize: 12.5)))),
                                                DataCell(
                                                  SizedBox(
                                                    width: stockWidth,
                                                    child: Text(
                                                      product.entryMode == 'cent' ? '${product.totalStockInCent.toStringAsFixed(1)} cent' : '${(product.totalStockInCent * 10).toInt()} pieces',
                                                      style: TextStyle(
                                                        fontWeight: FontWeight.bold,
                                                        fontSize: 12.5,
                                                        color: isOutOfStock
                                                            ? const Color(0xFFEF4444)
                                                            : isLowStock
                                                                ? const Color(0xFFF97316)
                                                                : const Color(0xFF16A34A),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                DataCell(
                                                  SizedBox(
                                                    width: statusWidth,
                                                    child: Align(
                                                      alignment: Alignment.centerLeft,
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                        decoration: BoxDecoration(
                                                          color: isOutOfStock
                                                              ? const Color(0xFFFEF2F2)
                                                              : isLowStock
                                                                  ? const Color(0xFFFFF7ED)
                                                                  : const Color(0xFFF0FDF4),
                                                          borderRadius: BorderRadius.circular(10),
                                                        ),
                                                        child: Text(
                                                          isOutOfStock ? 'OUT OF STOCK' : isLowStock ? 'LOW STOCK' : 'IN STOCK',
                                                          style: TextStyle(
                                                            fontSize: 10,
                                                            fontWeight: FontWeight.bold,
                                                            color: isOutOfStock
                                                                ? const Color(0xFFEF4444)
                                                                : isLowStock
                                                                    ? const Color(0xFFF97316)
                                                                    : const Color(0xFF16A34A),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                DataCell(
                                                    SizedBox(
                                                      width: actionsWidth,
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          IconButton(
                                                            icon: const Icon(Icons.add_business_outlined, color: Color(0xFF059669), size: 18),
                                                            tooltip: 'Restock',
                                                            onPressed: () => _showRestockDialog(context, product),
                                                            constraints: const BoxConstraints(),
                                                            padding: const EdgeInsets.all(4),
                                                          ),
                                                          IconButton(
                                                            icon: const Icon(Icons.edit_outlined, color: Color(0xFF2563EB), size: 18),
                                                            onPressed: () => _showProductForm(context, product: product),
                                                            constraints: const BoxConstraints(),
                                                            padding: const EdgeInsets.all(4),
                                                          ),
                                                          IconButton(
                                                            icon: const Icon(Icons.delete_outline_outlined, color: Color(0xFFEF4444), size: 18),
                                                            onPressed: () => _confirmDelete(context, product),
                                                            constraints: const BoxConstraints(),
                                                            padding: const EdgeInsets.all(4),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      })(),
          ),
          if (!productProvider.isLoading && productProvider.totalPages > 1)
            _buildPagination(productProvider.totalPages, productProvider),
        ],
      ),
    ),
  ),
);
}

  // Mobile-friendly inventory list: one readable card per product instead of a wide table
  Widget _buildMobileProductList(List<Product> products) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 12),
      itemCount: products.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final product = products[index];
        final isOutOfStock = product.totalStockInCent <= 0;
        final isLowStock = product.entryMode == 'piece'
            ? (product.stockQuantity > 0 && product.stockQuantity <= product.minStockLevel)
            : (product.totalStockInCent > 0 && product.totalStockInCent <= product.minStockLevel);
        final Color statusColor = isOutOfStock
            ? const Color(0xFFEF4444)
            : isLowStock
                ? const Color(0xFFF97316)
                : const Color(0xFF16A34A);
        final Color statusBg = isOutOfStock
            ? const Color(0xFFFEF2F2)
            : isLowStock
                ? const Color(0xFFFFF7ED)
                : const Color(0xFFF0FDF4);
        final String statusLabel = isOutOfStock ? 'OUT OF STOCK' : isLowStock ? 'LOW STOCK' : 'IN STOCK';
        final String stockText = product.entryMode == 'cent'
            ? '${product.totalStockInCent.toStringAsFixed(1)} cent'
            : '${(product.totalStockInCent * 10).toInt()} pcs';
        final String perCaseText = product.entryMode == 'cent'
            ? '${product.centInPerCs} cent'
            : '${(product.centInPerCs * 10).toInt()} pcs';

        Widget stat(String label, String value, {Color color = const Color(0xFF0F172A), bool bold = false}) {
          return Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8), letterSpacing: 0.3)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: TextStyle(
                          fontSize: 13, fontWeight: bold ? FontWeight.bold : FontWeight.w600, color: color)),
                ),
              ],
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isOutOfStock || isLowStock ? statusColor.withOpacity(0.35) : const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (product.brand.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    product.brand.toUpperCase(),
                                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(6)),
                                child: Text(
                                  statusLabel,
                                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: statusColor),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Actions',
                      icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF64748B), size: 20),
                      onSelected: (v) {
                        if (v == 'restock') _showRestockDialog(context, product);
                        if (v == 'edit') _showProductForm(context, product: product);
                        if (v == 'delete') _confirmDelete(context, product);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'restock',
                          child: Row(children: [
                            Icon(Icons.add_business_outlined, color: Color(0xFF059669), size: 18),
                            SizedBox(width: 10),
                            Text('Restock'),
                          ]),
                        ),
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(children: [
                            Icon(Icons.edit_outlined, color: Color(0xFF2563EB), size: 18),
                            SizedBox(width: 10),
                            Text('Edit'),
                          ]),
                        ),
                        PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(children: [
                            Icon(Icons.delete_outline_outlined, color: Color(0xFFEF4444), size: 18),
                            SizedBox(width: 10),
                            Text('Delete', style: TextStyle(color: Color(0xFFEF4444))),
                          ]),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    stat('PURCHASE', product.formattedPrice(product.purchasePrice)),
                    stat('SELLING', product.formattedPrice(product.sellingPrice), color: const Color(0xFF2563EB), bold: true),
                    stat('PER CASE', perCaseText),
                    stat('STOCK', stockText, color: statusColor, bold: true),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPagination(int totalPages, ProductProvider provider) {
    final currentPage = provider.currentPage;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 650;

        if (isMobile) {
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10.0, horizontal: 12.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Page $currentPage of $totalPages',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.first_page_outlined, size: 20),
                      onPressed: currentPage > 1 ? () => provider.fetchPage(1) : null,
                      color: const Color(0xFF2563EB),
                      disabledColor: const Color(0xFF94A3B8),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_left_outlined, size: 20),
                      onPressed: currentPage > 1 ? () => provider.fetchPage(currentPage - 1) : null,
                      color: const Color(0xFF2563EB),
                      disabledColor: const Color(0xFF94A3B8),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_outlined, size: 20),
                      onPressed: currentPage < totalPages ? () => provider.fetchPage(currentPage + 1) : null,
                      color: const Color(0xFF2563EB),
                      disabledColor: const Color(0xFF94A3B8),
                    ),
                    IconButton(
                      icon: const Icon(Icons.last_page_outlined, size: 20),
                      onPressed: currentPage < totalPages ? () => provider.fetchPage(totalPages) : null,
                      color: const Color(0xFF2563EB),
                      disabledColor: const Color(0xFF94A3B8),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildNavButton(
                    onTap: currentPage > 1 ? () => provider.fetchPage(1) : null,
                    icon: Icons.first_page_outlined,
                    label: 'FIRST',
                    enabled: currentPage > 1,
                  ),
                  const SizedBox(width: 8),
                  _buildNavButton(
                    onTap: currentPage > 1 ? () => provider.fetchPage(currentPage - 1) : null,
                    icon: Icons.chevron_left_outlined,
                    label: 'PREV',
                    enabled: currentPage > 1,
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Page $currentPage of $totalPages',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(width: 12),
                  ..._buildPageNumbers(currentPage, totalPages, provider),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildNavButton(
                    onTap: currentPage < totalPages ? () => provider.fetchPage(currentPage + 1) : null,
                    icon: Icons.chevron_right_outlined,
                    label: 'NEXT',
                    enabled: currentPage < totalPages,
                    iconOnRight: true,
                  ),
                  const SizedBox(width: 8),
                  _buildNavButton(
                    onTap: currentPage < totalPages ? () => provider.fetchPage(totalPages) : null,
                    icon: Icons.last_page_outlined,
                    label: 'LAST',
                    enabled: currentPage < totalPages,
                    iconOnRight: true,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNavButton({
    required VoidCallback? onTap,
    required IconData icon,
    required String label,
    required bool enabled,
    bool iconOnRight = false,
  }) {
    final color = enabled ? const Color(0xFF2563EB) : const Color(0xFF94A3B8);
    final children = <Widget>[
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 4),
      Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    ];

    if (iconOnRight) {
      final temp = children[0];
      children[0] = children[2];
      children[2] = temp;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: enabled ? const Color(0xFFEFF6FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }

  List<Widget> _buildPageNumbers(int currentPage, int totalPages, ProductProvider provider) {
    final List<dynamic> items = [];
    if (totalPages <= 1) return <Widget>[];

    items.add(1);

    int start = currentPage - 2;
    int end = currentPage + 2;

    if (start < 2) {
      end += (2 - start);
      start = 2;
    }
    if (end > totalPages - 1) {
      start -= (end - (totalPages - 1));
      end = totalPages - 1;
    }

    if (start < 2) {
      start = 2;
    }

    if (start > 2) {
      if (start == 3) {
        items.add(2);
      } else {
        items.add('...');
      }
    }

    for (int i = start; i <= end; i++) {
      if (i > 1 && i < totalPages) {
        items.add(i);
      }
    }

    if (end < totalPages - 1) {
      if (end == totalPages - 2) {
        items.add(totalPages - 1);
      } else {
        items.add('...');
      }
    }

    items.add(totalPages);

    return items.map((item) {
      if (item is String) {
        return Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          child: const Text(
            '...',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: Color(0xFF64748B),
            ),
          ),
        );
      } else {
        final pageNum = item as int;
        final isCurrent = pageNum == currentPage;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: InkWell(
            onTap: isCurrent ? null : () => provider.fetchPage(pageNum),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isCurrent ? const Color(0xFF2563EB) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isCurrent ? Colors.transparent : const Color(0xFFE2E8F0),
                ),
              ),
              child: Text(
                '$pageNum',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: isCurrent ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ),
          ),
        );
      }
    }).toList();
  }

  Widget _buildFilterChip({
    required String label,
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
    required Color color,
  }) {
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
          color: isActive ? Colors.white : const Color(0xFF64748B),
        ),
      ),
      avatar: Icon(
        icon,
        size: 14,
        color: isActive ? Colors.white : color,
      ),
      selected: isActive,
      onSelected: (_) => onTap(),
      selectedColor: color,
      backgroundColor: Colors.white,
      showCheckmark: false,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isActive ? Colors.transparent : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
      labelPadding: const EdgeInsets.only(right: 4),
      elevation: isActive ? 1 : 0,
      pressElevation: 2,
    );
  }

  void _showSortOptions(BuildContext context, ProductProvider provider) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Wrap(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Sort Inventory By',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20, color: Color(0xFF64748B)),
                    onPressed: () => Navigator.pop(context),
                  )
                ],
              ),
              const Divider(color: Color(0xFFE2E8F0)),
              _sortTile(
                title: 'Newest Added First',
                icon: Icons.calendar_month_outlined,
                active: _activeOrdering == '-created_at',
                onTap: () {
                  setState(() => _activeOrdering = '-created_at');
                  provider.setOrdering('-created_at');
                  Navigator.pop(context);
                },
              ),
              _sortTile(
                title: 'Price: Low to High',
                icon: Icons.trending_up_outlined,
                active: _activeOrdering == 'selling_price',
                onTap: () {
                  setState(() => _activeOrdering = 'selling_price');
                  provider.setOrdering('selling_price');
                  Navigator.pop(context);
                },
              ),
              _sortTile(
                title: 'Price: High to Low',
                icon: Icons.trending_down_outlined,
                active: _activeOrdering == '-selling_price',
                onTap: () {
                  setState(() => _activeOrdering = '-selling_price');
                  provider.setOrdering('-selling_price');
                  Navigator.pop(context);
                },
              ),
              _sortTile(
                title: 'Available Stock: Low to High',
                icon: Icons.warehouse_outlined,
                active: _activeOrdering == 'stock_quantity',
                onTap: () {
                  setState(() => _activeOrdering = 'stock_quantity');
                  provider.setOrdering('stock_quantity');
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sortTile({
    required String title,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: active ? const Color(0xFF2563EB) : const Color(0xFF64748B)),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: active ? FontWeight.bold : FontWeight.normal,
          color: active ? const Color(0xFF2563EB) : const Color(0xFF334155),
        ),
      ),
      trailing: active ? const Icon(Icons.check, color: Color(0xFF2563EB)) : null,
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  void _showBulkUploadDialog(BuildContext context, ProductProvider provider) {
    showDialog(
      context: context,
      builder: (context) {
        bool isUploading = false;
        String? uploadError;
        Map<String, dynamic>? uploadResult;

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
              title: const Row(
                children: [
                  Icon(Icons.cloud_upload_outlined, color: Color(0xFF2563EB)),
                  SizedBox(width: 8),
                  Text('Bulk Add Products', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                ],
              ),
              content: Container(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Download our template file, fill in your product details, and upload the CSV file here to add or update products in bulk.',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                    ),
                    const SizedBox(height: 20),
                    
                    // Download Section
                    Row(
                      children: [
                        const Icon(Icons.description_outlined, color: Color(0xFF64748B), size: 20),
                        const SizedBox(width: 8),
                        const Text('1. Get Excel/CSV Template', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                        const Spacer(),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFEFF6FF),
                            foregroundColor: const Color(0xFF2563EB),
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () async {
                            final templateText = await provider.downloadTemplate();
                            if (templateText != null) {
                              String? savePath = await FilePicker.saveFile(
                                dialogTitle: 'Save CSV Template',
                                fileName: 'products_template.csv',
                                type: FileType.custom,
                                allowedExtensions: ['csv'],
                              );
                              if (savePath != null) {
                                final file = File(savePath);
                                await file.writeAsString(templateText);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Template saved successfully!')),
                                );
                              }
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Failed to download template.')),
                              );
                            }
                          },
                          icon: const Icon(Icons.download_outlined, size: 14),
                          label: const Text('Download', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        )
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Color(0xFFE2E8F0)),
                    const SizedBox(height: 16),
                    
                    // Upload Section
                    Row(
                      children: [
                        const Icon(Icons.upload_file_outlined, color: Color(0xFF64748B), size: 20),
                        const SizedBox(width: 8),
                        const Text('2. Upload Completed CSV', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                        const Spacer(),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: isUploading
                              ? null
                              : () async {
                                  FilePickerResult? result = await FilePicker.pickFiles(
                                    type: FileType.custom,
                                    allowedExtensions: ['csv'],
                                    withData: true,
                                  );

                                  if (result != null && result.files.isNotEmpty) {
                                    setDialogState(() {
                                      isUploading = true;
                                      uploadError = null;
                                      uploadResult = null;
                                    });

                                    final file = result.files.first;
                                    final fileBytes = file.bytes;
                                    final fileName = file.name;

                                    if (fileBytes != null) {
                                      final res = await provider.bulkUploadProducts(fileBytes, fileName);
                                      setDialogState(() {
                                        isUploading = false;
                                        if (res != null && res['success'] == true) {
                                          uploadResult = res;
                                        } else {
                                          uploadError = res?['error'] ?? 'Upload failed';
                                        }
                                      });
                                    } else if (file.path != null) {
                                      final localBytes = File(file.path!).readAsBytesSync();
                                      final res = await provider.bulkUploadProducts(localBytes, fileName);
                                      setDialogState(() {
                                        isUploading = false;
                                        if (res != null && res['success'] == true) {
                                          uploadResult = res;
                                        } else {
                                          uploadError = res?['error'] ?? 'Upload failed';
                                        }
                                      });
                                    } else {
                                      setDialogState(() {
                                        isUploading = false;
                                        uploadError = 'Could not read file data.';
                                      });
                                    }
                                  }
                                },
                          icon: isUploading
                              ? const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.file_upload_outlined, size: 14),
                          label: Text(
                            isUploading ? 'Uploading...' : 'Select File',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        )
                      ],
                    ),
                    
                    if (isUploading) ...[
                      const SizedBox(height: 20),
                      const Center(child: CircularProgressIndicator(color: Color(0xFF2563EB))),
                    ],

                    if (uploadError != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Text(
                          uploadError!,
                          style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12.5),
                        ),
                      )
                    ],

                    if (uploadResult != null) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.check_circle_outline, color: Color(0xFF16A34A), size: 18),
                                SizedBox(width: 6),
                                Text('Upload Completed Successfully', style: TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.bold, fontSize: 13)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('Created: ${uploadResult!['created_count']} products', style: const TextStyle(fontSize: 12)),
                            Text('Updated: ${uploadResult!['updated_count']} products', style: const TextStyle(fontSize: 12)),
                            if (uploadResult!['errors'] != null && (uploadResult!['errors'] as List).isNotEmpty) ...[
                              const SizedBox(height: 8),
                              const Text('Errors / Warnings:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFFD97706))),
                              const SizedBox(height: 4),
                              Container(
                                constraints: const BoxConstraints(maxHeight: 100),
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: (uploadResult!['errors'] as List).length,
                                  itemBuilder: (context, index) {
                                    return Text(
                                      '- ${(uploadResult!['errors'] as List)[index]}',
                                      style: const TextStyle(color: Color(0xFFB45309), fontSize: 11),
                                    );
                                  },
                                ),
                              )
                            ]
                          ],
                        ),
                      )
                    ]
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        ),
      );
    },
  );
}

void _showRestockDialog(BuildContext context, Product product) {
  final _formKey = GlobalKey<FormState>();
  int additionalCases = 0;
  bool isSubmitting = false;

  showDialog(
    context: context,
    builder: (context) => CallbackShortcuts(
      bindings: {
        SingleActivator(LogicalKeyboardKey.escape): () {
          Navigator.pop(context);
        },
      },
      child: StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.add_business_outlined, color: Color(0xFF059669)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Restock: ${product.name}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    _buildRestockInfoRow('Current Cases', '${product.noOfCase} cs'),
                    const SizedBox(height: 4),
                    _buildRestockInfoRow('Total Stock', '${product.totalStockInCent.toStringAsFixed(1)} cent'),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                decoration: InputDecoration(
                  labelText: 'Additional Cases to Add',
                  hintText: 'e.g. 5',
                  prefixIcon: const Icon(Icons.inventory_2_outlined),
                  suffixText: 'cs',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  filled: true,
                  fillColor: Colors.white,
                ),
                keyboardType: TextInputType.number,
                autofocus: true,
                validator: (value) {
                  if (value == null || value.isEmpty) return 'Enter quantity';
                  final n = int.tryParse(value);
                  if (n == null || n < 0) return 'Enter a valid positive number';
                  return null;
                },
                onSaved: (value) => additionalCases = int.parse(value!),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: isSubmitting ? null : () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            onPressed: isSubmitting
                ? null
                : () async {
                    if (_formKey.currentState!.validate()) {
                      _formKey.currentState!.save();
                      setDialogState(() => isSubmitting = true);

                      final provider = Provider.of<ProductProvider>(context, listen: false);
                      final success = await provider.updateProduct(product.uuid, {
                        'no_of_case': product.noOfCase + additionalCases,
                      });

                      if (success) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('${product.name} restocked by $additionalCases cases!'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      } else {
                        setDialogState(() => isSubmitting = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Failed to update stock. Please try again.'),
                            backgroundColor: Color(0xFFEF4444),
                          ),
                        );
                      }
                    }
                  },
            child: isSubmitting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('CONFIRM RESTOCK', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ),
  ),
);
}

  Widget _buildRestockInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
      ],
    );
  }

  void _showProductForm(BuildContext context, {Product? product}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ProductForm(product: product),
      ),
    );
  }

  void _handleExport(BuildContext context, ProductProvider provider) async {
    final csvData = await provider.exportProducts();
    if (csvData != null) {
      // Determine file name based on current filter
      String filterType = provider.stockFilter;
      String typeLabel;
      switch (filterType) {
        case 'low_stock':
          typeLabel = 'low_stock';
          break;
        case 'out_of_stock':
          typeLabel = 'out_of_stock';
          break;
        case 'top_sellers':
          typeLabel = 'top_sellers';
          break;
        default:
          typeLabel = 'all_products';
      }

      final String timestamp = DateFormat('yyyy-MM-dd_HHmmss').format(DateTime.now());
      final String fileName = 'inventory_${typeLabel}_$timestamp.csv';

      String? savePath = await FilePicker.saveFile(
        dialogTitle: 'Save Inventory Export',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (savePath != null) {
        final file = File(savePath);
        await file.writeAsString(csvData);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Inventory exported successfully!'),
            backgroundColor: Color(0xFF059669),
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to export inventory.'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
    }
  }

  void _confirmDelete(BuildContext context, Product product) {
    showDialog(
      context: context,
      builder: (context) => CallbackShortcuts(
        bindings: {
          SingleActivator(LogicalKeyboardKey.escape): () {
            Navigator.pop(context);
          },
        },
        child: AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_outlined, color: Color(0xFFEF4444)),
              SizedBox(width: 8),
              Text('Delete Product', style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
            ],
          ),
          content: RichText(
            text: TextSpan(
              style: const TextStyle(color: Color(0xFF475569), fontSize: 14.5),
              children: [
                const TextSpan(text: 'Are you sure you want to permanently delete '),
                TextSpan(
                  text: product.name,
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                const TextSpan(text: '? This action cannot be undone.'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              onPressed: () {
                Provider.of<ProductProvider>(context, listen: false).deleteProduct(product.uuid);
                Navigator.pop(context);
              },
              child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}


