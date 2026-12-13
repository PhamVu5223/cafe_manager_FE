// lib/documents_page.dart
// TÀI LIỆU NHÂN SỰ: 2 tab.
//   - "Tài liệu": quy định quán, quy trình... gõ thẳng nội dung trong app
//     và/hoặc dán link ngoài (Google Docs, PDF...). Xem theo danh mục.
//   - "Lỗi & mức phạt": bảng tên lỗi vi phạm + số tiền phạt, để mọi người biết
//     trước luật; quản lý/admin thêm sửa xóa. Dùng chung với ô "Phạt" ở Bảng
//     lương (payroll_page.dart có nút "Chọn từ danh sách lỗi").
// Mọi vai trò xem được; chỉ quản lý và admin thêm/sửa/xóa (canManage).
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'leave_shift_widgets.dart';

class DocumentsPage extends StatefulWidget {
  /// true nếu tài khoản đang đăng nhập là quản lý hoặc admin.
  final bool canManage;
  const DocumentsPage({super.key, required this.canManage});

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Tài liệu nhân sự'),
        bottom: TabBar(
          controller: _tab,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(text: 'Tài liệu'),
            Tab(text: 'Lỗi & mức phạt'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _DocsTab(canManage: widget.canManage),
          _ViolationsTab(canManage: widget.canManage),
        ],
      ),
    );
  }
}

// =====================================================================
// TAB 1: TÀI LIỆU
// =====================================================================
class _DocsTab extends StatefulWidget {
  final bool canManage;
  const _DocsTab({required this.canManage});

  @override
  State<_DocsTab> createState() => _DocsTabState();
}

class _DocsTabState extends State<_DocsTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _danhmuc = [];
  List<Map<String, dynamic>> _tailieu = [];
  int? _locDanhmuc; // null = tất cả, 0 = chưa phân loại

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('tl_ds');
      final m = Map<String, dynamic>.from(res as Map);
      if (!mounted) return;
      setState(() {
        _danhmuc = asList(m['danhmuc']);
        _tailieu = asList(m['tailieu']);
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---------- quản lý danh mục ----------
  Future<void> _addCategory([Map<String, dynamic>? old]) async {
    final ctl = TextEditingController(text: old == null ? '' : '${old['ten']}');
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(old == null ? 'Thêm danh mục' : 'Sửa tên danh mục'),
          content: TextField(
            controller: ctl,
            autofocus: true,
            maxLength: 60,
            decoration: InputDecoration(labelText: 'Tên danh mục', errorText: err),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
              onPressed: () {
                if (ctl.text.trim().length < 2) {
                  setD(() => err = 'Tối thiểu 2 ký tự');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await callRpc('tl_luu_danhmuc', {
        'p_ma': old?['madanhmuc'],
        'p_ten': ctl.text.trim(),
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu danh mục');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _deleteCategory(Map<String, dynamic> d) async {
    final ok = await confirmDialog(context,
        title: 'Xóa danh mục "${d['ten']}"?',
        message:
        'Các tài liệu đang ở danh mục này sẽ chuyển về "Chưa phân loại", không bị xóa.',
        okText: 'Xóa',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await callRpc('tl_xoa_danhmuc', {'p_ma': d['madanhmuc']});
      if (!mounted) return;
      setState(() {
        if (_locDanhmuc == d['madanhmuc']) _locDanhmuc = null;
      });
      showMsg(context, 'Đã xóa danh mục');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  // ---------- quản lý tài liệu ----------
  Future<void> _addOrEditDoc([Map<String, dynamic>? old]) async {
    final tenCtl = TextEditingController(text: old == null ? '' : '${old['ten']}');
    final motaCtl =
    TextEditingController(text: old == null ? '' : '${old['mota'] ?? ''}');
    final noidungCtl =
    TextEditingController(text: old == null ? '' : '${old['noidung'] ?? ''}');
    final linkCtl =
    TextEditingController(text: old == null ? '' : '${old['link'] ?? ''}');
    int? madanhmuc = old?['madanhmuc'];
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(old == null ? 'Thêm tài liệu' : 'Sửa tài liệu'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: tenCtl,
                      decoration: const InputDecoration(labelText: 'Tên tài liệu'),
                      validator: (v) => (v ?? '').trim().length < 2
                          ? 'Nhập tên (tối thiểu 2 ký tự)'
                          : null,
                    ),
                    DropdownButtonFormField<int?>(
                      initialValue: madanhmuc,
                      decoration: const InputDecoration(labelText: 'Danh mục'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Chưa phân loại')),
                        for (final d in _danhmuc)
                          DropdownMenuItem(
                              value: d['madanhmuc'] as int,
                              child: Text('${d['ten']}')),
                      ],
                      onChanged: (v) => setD(() => madanhmuc = v),
                    ),
                    TextFormField(
                      controller: motaCtl,
                      maxLength: 500,
                      decoration: const InputDecoration(labelText: 'Mô tả ngắn (tùy chọn)'),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                        'Điền nội dung ngay dưới đây, hoặc dán link ngoài, hoặc cả hai '
                            '(phải có ít nhất một trong hai):',
                        style: TextStyle(fontSize: 12, color: AppStyle.soft)),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: noidungCtl,
                      minLines: 4,
                      maxLines: 12,
                      maxLength: 20000,
                      decoration: const InputDecoration(
                          labelText: 'Nội dung (gõ thẳng, hiện ngay trong app)',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder()),
                    ),
                    TextFormField(
                      controller: linkCtl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                          labelText: 'Đường link ngoài (tùy chọn)',
                          hintText: 'https://...'),
                      validator: (v) {
                        final s = (v ?? '').trim();
                        if (s.isEmpty) return null;
                        return RegExp(r'^https?://').hasMatch(s)
                            ? null
                            : 'Link phải bắt đầu bằng http:// hoặc https://';
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                if (noidungCtl.text.trim().isEmpty && linkCtl.text.trim().isEmpty) {
                  showMsg(ctx, 'Phải nhập nội dung hoặc đường link');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await callRpc('tl_luu', {
        'p_ma': old?['matailieu'],
        'p_ten': tenCtl.text.trim(),
        'p_mota': motaCtl.text.trim(),
        'p_noidung': noidungCtl.text.trim(),
        'p_link': linkCtl.text.trim(),
        'p_madanhmuc': madanhmuc,
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu tài liệu');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _deleteDoc(Map<String, dynamic> t) async {
    final ok = await confirmDialog(context,
        title: 'Xóa tài liệu?',
        message: '${t['ten']}',
        okText: 'Xóa',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await callRpc('tl_xoa', {'p_ma': t['matailieu']});
      if (!mounted) return;
      showMsg(context, 'Đã xóa tài liệu');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _openDoc(Map<String, dynamic> t) async {
    final noidung = (t['noidung'] as String?)?.trim();
    final link = (t['link'] as String?)?.trim();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (ctx, scroll) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${t['ten']}',
                  style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: AppStyle.primary)),
              if (t['mota'] != null && '${t['mota']}'.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('${t['mota']}',
                    style: const TextStyle(fontSize: 13, color: AppStyle.soft)),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  controller: scroll,
                  children: [
                    if (noidung != null && noidung.isNotEmpty)
                      Text(noidung, style: const TextStyle(color: AppStyle.ink, height: 1.4)),
                  ],
                ),
              ),
              if (link != null && link.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final uri = Uri.tryParse(link);
                      if (uri != null && await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      } else if (ctx.mounted) {
                        showMsg(ctx, 'Không mở được link này');
                      }
                    },
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Mở liên kết ngoài'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(_error!, _load);

    final list = _locDanhmuc == null
        ? _tailieu
        : _locDanhmuc == 0
        ? _tailieu.where((t) => t['madanhmuc'] == null).toList()
        : _tailieu.where((t) => t['madanhmuc'] == _locDanhmuc).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _chip('Tất cả', _locDanhmuc == null, () => setState(() => _locDanhmuc = null)),
                for (final d in _danhmuc)
                  _chip('${d['ten']} (${d['so_tailieu']})', _locDanhmuc == d['madanhmuc'],
                          () => setState(() => _locDanhmuc = d['madanhmuc'] as int)),
                if (widget.canManage)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: ActionChip(
                      avatar: const Icon(Icons.add, size: 16),
                      label: const Text('Danh mục'),
                      onPressed: () => _addCategory(),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (widget.canManage && _locDanhmuc != null && _locDanhmuc != 0)
            Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    onPressed: () => _addCategory(
                        _danhmuc.firstWhere((d) => d['madanhmuc'] == _locDanhmuc)),
                    icon: const Icon(Icons.edit, size: 16),
                    label: const Text('Sửa tên'),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: AppStyle.danger),
                    onPressed: () => _deleteCategory(
                        _danhmuc.firstWhere((d) => d['madanhmuc'] == _locDanhmuc)),
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Xóa danh mục'),
                  ),
                ],
              ),
            ),
          if (list.isEmpty)
            const EmptyNote('Chưa có tài liệu nào')
          else
            for (final t in list)
              CardBox(
                child: InkWell(
                  onTap: () => _openDoc(t),
                  child: Row(
                    children: [
                      const Icon(Icons.description_outlined, color: AppStyle.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${t['ten']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, color: AppStyle.ink)),
                            if (t['mota'] != null && '${t['mota']}'.trim().isNotEmpty)
                              Text('${t['mota']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
                          ],
                        ),
                      ),
                      if (widget.canManage) ...[
                        IconButton(
                          icon: const Icon(Icons.edit, size: 20),
                          color: AppStyle.soft,
                          onPressed: () => _addOrEditDoc(t),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 20),
                          color: AppStyle.danger,
                          onPressed: () => _deleteDoc(t),
                        ),
                      ] else
                        const Icon(Icons.chevron_right, color: AppStyle.soft),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap()),
  );
}

// =====================================================================
// TAB 2: LỖI & MỨC PHẠT
// =====================================================================
class _ViolationsTab extends StatefulWidget {
  final bool canManage;
  const _ViolationsTab({required this.canManage});

  @override
  State<_ViolationsTab> createState() => _ViolationsTabState();
}

class _ViolationsTabState extends State<_ViolationsTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _all = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('tl_ds_loaiphat');
      if (!mounted) return;
      setState(() => _all = asList(res));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addOrEdit([Map<String, dynamic>? old]) async {
    final tenCtl = TextEditingController(text: old == null ? '' : '${old['tenloi']}');
    final motaCtl = TextEditingController(text: old == null ? '' : '${old['mota'] ?? ''}');
    final mucCtl = TextEditingController(
        text: old == null ? '' : '${(old['mucphat'] as num).round()}');
    final thuTuCtl =
    TextEditingController(text: old == null ? '${_all.length + 1}' : '${old['thutu']}');
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(old == null ? 'Thêm lỗi vi phạm' : 'Sửa lỗi vi phạm'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: tenCtl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Tên lỗi'),
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Nhập tên lỗi (tối thiểu 2 ký tự)'
                      : null,
                ),
                TextFormField(
                  controller: motaCtl,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'Mô tả (tùy chọn)'),
                ),
                TextFormField(
                  controller: mucCtl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Mức phạt', suffixText: 'đ'),
                  validator: (v) =>
                  (num.tryParse(v ?? '') ?? -1) < 0 ? 'Số không hợp lệ' : null,
                ),
                TextFormField(
                  controller: thuTuCtl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Thứ tự hiển thị', helperText: 'Số nhỏ hiện trước'),
                  validator: (v) => int.tryParse(v ?? '') == null ? 'Nhập số' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await callRpc('ql_luu_loaiphat', {
        'p_ma': old?['maloaiphat'],
        'p_ten': tenCtl.text.trim(),
        'p_mota': motaCtl.text.trim(),
        'p_mucphat': num.parse(mucCtl.text),
        'p_thutu': int.parse(thuTuCtl.text),
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  Future<void> _delete(Map<String, dynamic> l) async {
    final ok = await confirmDialog(context,
        title: 'Xóa lỗi "${l['tenloi']}"?',
        message: 'Các khoản phạt đã nhập trước đây ở Bảng lương không bị ảnh hưởng.',
        okText: 'Xóa',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await callRpc('ql_xoa_loaiphat', {'p_ma': l['maloaiphat']});
      if (!mounted) return;
      showMsg(context, 'Đã xóa');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(_error!, _load);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          const InfoBanner(
              'Danh sách lỗi và mức phạt tham khảo. Khi nhập "Phạt" ở Bảng lương '
                  'có thể chọn thẳng từ danh sách này cho nhanh và thống nhất.'),
          const SizedBox(height: 12),
          if (widget.canManage)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
                onPressed: () => _addOrEdit(),
                icon: const Icon(Icons.add),
                label: const Text('Thêm lỗi'),
              ),
            ),
          const SizedBox(height: 8),
          if (_all.isEmpty)
            const EmptyNote('Chưa khai báo lỗi nào')
          else
            for (final l in _all)
              CardBox(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${l['tenloi']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, color: AppStyle.ink)),
                          if (l['mota'] != null && '${l['mota']}'.trim().isNotEmpty)
                            Text('${l['mota']}',
                                style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
                        ],
                      ),
                    ),
                    Text('${vnd(l['mucphat'] as num)} đ',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: AppStyle.danger)),
                    if (widget.canManage) ...[
                      IconButton(
                        icon: const Icon(Icons.edit, size: 20),
                        color: AppStyle.soft,
                        onPressed: () => _addOrEdit(l),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        color: AppStyle.danger,
                        onPressed: () => _delete(l),
                      ),
                    ],
                  ],
                ),
              ),
        ],
      ),
    );
  }
}