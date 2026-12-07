// STATUS: belum dikompilasi.
class Category {
  Category(this.id, this.name);
  final int id;
  final String name;
}

class Product {
  Product({
    this.id,
    required this.categoryId,
    this.categoryName = '',
    required this.name,
    required this.price,
    this.photoPath,
    this.isAvailable = true,
    this.isCateringPackage = false,
    this.variantCount = 0,
  });
  final int? id;
  final int categoryId;
  final String categoryName;
  final String name;
  final int price;
  final String? photoPath;
  final bool isAvailable;
  final bool isCateringPackage;
  final int variantCount;

  factory Product.fromRow(Map<String, Object?> r) => Product(
        id: r['id'] as int,
        categoryId: r['category_id'] as int,
        categoryName: r['category_name'] as String,
        name: r['name'] as String,
        price: r['price'] as int,
        photoPath: r['photo_path'] as String?,
        isAvailable: r['is_available'] == 1,
        isCateringPackage: r['is_catering_package'] == 1,
        variantCount: r['variant_count'] as int,
      );
}

class TopProduct {
  TopProduct(this.name, this.qty);
  final String name;
  final int qty;
}

class DashboardSummary {
  DashboardSummary({
    required this.salesByMethod,
    required this.transactionCount,
    required this.openOrders,
    required this.cateringActive,
    required this.cateringReceived,
    required this.expenses,
    required this.topProducts,
  });
  final Map<String, int> salesByMethod; // cash/transfer/qris
  final int transactionCount;
  final int openOrders;
  final int cateringActive;
  final int cateringReceived;
  final int expenses;
  final List<TopProduct> topProducts;

  int get cash => salesByMethod['cash'] ?? 0;
  int get transfer => salesByMethod['transfer'] ?? 0;
  int get qris => salesByMethod['qris'] ?? 0;
  int get omzet => cash + transfer + qris;
  /// Bukan laba bersih: biaya bahan belum dihitung.
  int get omzetMinusExpenses => omzet - expenses;
}
