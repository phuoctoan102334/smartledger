/// 11 danh mục mặc định tiếng Việt (FR-CAT-01) — seed một lần khi tạo CSDL.
///
/// [id] là UUID v7 hợp lệ, cố định: seed xác định được, đồng bộ nhận diện
/// cùng một dòng trên nhiều thiết bị. [kind] là chuỗi `'expense' | 'income'`
/// (đúng giá trị cột `kind`) để file này không phụ thuộc feature nào.
class DefaultCategory {
  const DefaultCategory({
    required this.id,
    required this.name,
    required this.kind,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final String kind;
  final int sortOrder;
}

const List<DefaultCategory> kDefaultCategories = [
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000001',
    name: 'Ăn uống',
    kind: 'expense',
    sortOrder: 1,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000002',
    name: 'Đi lại',
    kind: 'expense',
    sortOrder: 2,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000003',
    name: 'Mua sắm',
    kind: 'expense',
    sortOrder: 3,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000004',
    name: 'Nhà ở',
    kind: 'expense',
    sortOrder: 4,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000005',
    name: 'Hóa đơn & Tiện ích',
    kind: 'expense',
    sortOrder: 5,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000006',
    name: 'Giải trí',
    kind: 'expense',
    sortOrder: 6,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000007',
    name: 'Sức khỏe',
    kind: 'expense',
    sortOrder: 7,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000008',
    name: 'Giáo dục',
    kind: 'expense',
    sortOrder: 8,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-000000000009',
    name: 'Cá nhân',
    kind: 'expense',
    sortOrder: 9,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-00000000000a',
    name: 'Quà tặng',
    kind: 'expense',
    sortOrder: 10,
  ),
  DefaultCategory(
    id: '018f0000-0000-7000-8000-00000000000b',
    name: 'Thu nhập',
    kind: 'income',
    sortOrder: 11,
  ),
];
