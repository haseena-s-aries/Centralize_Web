// lib/dev_docs_page.dart
//
// Dependencies to add in pubspec.yaml:
//   file_picker: ^6.1.1
//   http: ^1.2.0        (you likely already have this)
//   intl: ^0.19.0
//   flutter_markdown: ^0.6.22
//
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ApiConfig.dart';
import 'DashboardPage.dart'; // for AppTheme, themeNotifier

// ════════════════════════════════════════════════════════════════
//  DEV DOCS PAGE
// ════════════════════════════════════════════════════════════════
class DevDocsPage extends StatefulWidget {
  final String jwt;
  final String currentUserEmail;
  final String currentUserRole;

  const DevDocsPage({
    super.key,
    required this.jwt,
    required this.currentUserEmail,
    required this.currentUserRole,
  });

  @override
  State<DevDocsPage> createState() => _DevDocsPageState();
}

class _DevDocsPageState extends State<DevDocsPage> {
  List<_DocItem> _docs = [];
  List<String> _categories = ['All'];
  String _selectedCategory = 'All';
  String _searchQuery = '';
  bool _loading = true;
  String? _error;

  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchDocs();
    _fetchCategories();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── API: Fetch docs ────────────────────────────────────────────
  Future<void> _fetchDocs() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final params = <String, String>{};
      if (_selectedCategory != 'All') params['category'] = _selectedCategory;
      if (_searchQuery.isNotEmpty) params['search'] = _searchQuery;

      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/dev-docs',
      ).replace(queryParameters: params.isNotEmpty ? params : null);

      final res = await http.get(uri, headers: _authHeaders);

      if (res.statusCode == 200) {
        final List data = jsonDecode(res.body);
        setState(() {
          _docs = data.map((d) => _DocItem.fromJson(d)).toList();
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Failed to load documents.';
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Unable to load developer documents. Please check your connection and try again.';
        _loading = false;
      });
    }
  }

  // ── API: Fetch categories ──────────────────────────────────────
  Future<void> _fetchCategories() async {
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/dev-docs/categories'),
        headers: _authHeaders,
      );
      if (res.statusCode == 200) {
        final List data = jsonDecode(res.body);
        setState(() {
          _categories = ['All', ...data.map((e) => e.toString())];
        });
      }
    } catch (_) {}
  }

  // ── API: Delete doc ───────────────────────────────────────────
  Future<void> _deleteDoc(int id, String title) async {
    final confirmed = await _showConfirmDialog(
      'Delete "$title"?',
      'This cannot be undone.',
    );
    if (!confirmed) return;

    try {
      final res = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/dev-docs/$id'),
        headers: _authHeaders,
      );
      if (res.statusCode == 200) {
        _showSnack('Document deleted.', success: true);
        _fetchDocs();
        _fetchCategories();
      } else {
        final body = jsonDecode(res.body);
        _showSnack(body['error'] ?? 'Delete failed.');
      }
    } catch (e) {
      _showSnack('Error: $e');
    }
  }

  // ── Download / open doc ────────────────────────────────────────
  Future<void> _openDoc(int id) async {
    final url = '${ApiConfig.baseUrl}/dev-docs/$id/download';
    final uri = Uri.parse(url);
    // Add JWT as query param for web download
    final uriWithToken = uri.replace(
      queryParameters: {'access_token': widget.jwt},
    );
    if (await canLaunchUrl(uriWithToken)) {
      await launchUrl(uriWithToken, mode: LaunchMode.externalApplication);
    } else {
      _showSnack('Cannot open document.');
    }
  }

  Map<String, String> get _authHeaders => {
    'Authorization': 'Bearer ${widget.jwt}',
    'Accept': 'application/json',
  };

  void _showSnack(String msg, {bool success = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: success
            ? const Color(0xFF2E7D32)
            : const Color(0xFFC62828),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<bool> _showConfirmDialog(String title, String body) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'Delete',
                  style: TextStyle(color: Color(0xFFC62828)),
                ),
              ),
            ],
          ),
        ) ??
        false;
  }

  List<_DocItem> get _filteredDocs => _docs;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, _) {
        final isDark = mode == ThemeMode.dark;
        final theme = AppTheme(isDark);
        return Scaffold(
          backgroundColor: theme.bg,
          body: Row(
            children: [
              // ── Sidebar ────────────────────────────────────────
              _DocsSidebar(
                categories: _categories,
                selected: _selectedCategory,
                theme: theme,
                onSelect: (c) {
                  setState(() => _selectedCategory = c);
                  _fetchDocs();
                },
                onBack: () => Navigator.pop(context),
              ),
              // ── Main ───────────────────────────────────────────
              Expanded(
                child: Column(
                  children: [
                    _DocsTopBar(
                      theme: theme,
                      searchController: _searchController,
                      onSearch: (q) {
                        setState(() => _searchQuery = q);
                        _fetchDocs();
                      },
                      onUpload: () => _showUploadSheet(theme),
                    ),
                    Expanded(child: _buildBody(theme)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(AppTheme theme) {
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: AppTheme.accent1));
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: Colors.red.shade300,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.textSec)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _fetchDocs, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_docs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.description_outlined, size: 56, color: theme.textMuted),
            const SizedBox(height: 12),
            Text(
              'No documents yet.\nBe the first to upload!',
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.textSec, fontSize: 15),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchDocs,
      color: AppTheme.accent1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth > 1100
              ? 3
              : constraints.maxWidth > 700
              ? 2
              : 1;
          final cardW = (constraints.maxWidth - 32 - (cols - 1) * 16) / cols;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            physics: const AlwaysScrollableScrollPhysics(),
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              children: _docs.map((doc) {
                return SizedBox(
                  width: cardW,
                  child: _DocCard(
                    doc: doc,
                    theme: theme,
                    currentUserEmail: widget.currentUserEmail,
                    currentUserRole: widget.currentUserRole,
                    onOpen: () => _openDoc(doc.id),
                    onDelete: () => _deleteDoc(doc.id, doc.title),
                  ),
                );
              }).toList(),
            ),
          );
        },
      ),
    );
  }

  // ── Upload Bottom Sheet ────────────────────────────────────────
  void _showUploadSheet(AppTheme theme) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UploadSheet(
        jwt: widget.jwt,
        theme: theme,
        onUploaded: () {
          _fetchDocs();
          _fetchCategories();
        },
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  SIDEBAR
// ════════════════════════════════════════════════════════════════
class _DocsSidebar extends StatelessWidget {
  final List<String> categories;
  final String selected;
  final AppTheme theme;
  final ValueChanged<String> onSelect;
  final VoidCallback onBack;

  const _DocsSidebar({
    required this.categories,
    required this.selected,
    required this.theme,
    required this.onSelect,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 220,
      decoration: BoxDecoration(
        color: t.bgCard,
        border: Border(right: BorderSide(color: t.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.border)),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: onBack,
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 18,
                    color: t.textMuted,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7C6EF7), Color(0xFFB8AFFF)],
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.description_rounded,
                    color: Colors.white,
                    size: 15,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Dev Docs',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: t.textPri,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'CATEGORIES',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: t.textMuted,
                letterSpacing: 1.3,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: categories.map((c) {
                final isSelected = c == selected;
                return GestureDetector(
                  onTap: () => onSelect(c),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppTheme.accent1.withOpacity(0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.accent1.withOpacity(0.35)
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          c == 'All'
                              ? Icons.grid_view_rounded
                              : Icons.folder_outlined,
                          size: 14,
                          color: isSelected ? AppTheme.accent1 : t.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            c,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: isSelected ? AppTheme.accent1 : t.textSec,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  TOP BAR
// ════════════════════════════════════════════════════════════════
class _DocsTopBar extends StatelessWidget {
  final AppTheme theme;
  final TextEditingController searchController;
  final ValueChanged<String> onSearch;
  final VoidCallback onUpload;

  const _DocsTopBar({
    required this.theme,
    required this.searchController,
    required this.onSearch,
    required this.onUpload,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: t.bgCard,
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Developer Documentation',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: t.textPri,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Upload, browse, and share internal docs',
                  style: TextStyle(fontSize: 12, color: t.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Search
          SizedBox(
            width: 220,
            child: TextField(
              controller: searchController,
              onChanged: onSearch,
              style: TextStyle(fontSize: 13, color: t.textPri),
              decoration: InputDecoration(
                hintText: 'Search docs...',
                hintStyle: TextStyle(color: t.textMuted, fontSize: 13),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: t.textMuted,
                ),
                filled: true,
                fillColor: t.bgSurface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: t.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: t.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppTheme.accent1),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Upload button
          GestureDetector(
            onTap: onUpload,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF7C6EF7), Color(0xFF9B8FFF)],
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF7C6EF7).withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.upload_rounded, color: Colors.white, size: 15),
                  SizedBox(width: 7),
                  Text(
                    'Upload Doc',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  DOC CARD
// ════════════════════════════════════════════════════════════════
class _DocCard extends StatefulWidget {
  final _DocItem doc;
  final AppTheme theme;
  final String currentUserEmail;
  final String currentUserRole;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  const _DocCard({
    required this.doc,
    required this.theme,
    required this.currentUserEmail,
    required this.currentUserRole,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  State<_DocCard> createState() => _DocCardState();
}

class _DocCardState extends State<_DocCard> {
  bool _hovered = false;

  bool get _canDelete =>
      widget.currentUserRole == 'Admin' ||
      widget.doc.uploaderEmail == widget.currentUserEmail;

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    final t = widget.theme;
    final isPdf = doc.fileType == 'pdf';

    final accentColor = isPdf
        ? const Color(0xFFE53935)
        : const Color(0xFF1565C0);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: _hovered
            ? (Matrix4.identity()..translate(0.0, -3.0))
            : Matrix4.identity(),
        decoration: BoxDecoration(
          color: t.bgCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _hovered ? accentColor.withOpacity(0.4) : t.border,
          ),
          boxShadow: _hovered
              ? [
                  BoxShadow(
                    color: accentColor.withOpacity(0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withOpacity(t.isDark ? 0.2 : 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header row ──────────────────────────────────
              Row(
                children: [
                  // File type icon
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isPdf
                          ? Icons.picture_as_pdf_rounded
                          : Icons.article_rounded,
                      color: accentColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doc.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: t.textPri,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        _CategoryBadge(category: doc.category),
                      ],
                    ),
                  ),
                  if (_canDelete)
                    GestureDetector(
                      onTap: widget.onDelete,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: Colors.red.withOpacity(0.2),
                          ),
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          size: 14,
                          color: Colors.red,
                        ),
                      ),
                    ),
                ],
              ),

              // ── Description ─────────────────────────────────
              if (doc.description != null && doc.description!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  doc.description!,
                  style: TextStyle(fontSize: 12, color: t.textSec, height: 1.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],

              // ── Tags ────────────────────────────────────────
              if (doc.tags != null && doc.tags!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: doc.tags!
                      .split(',')
                      .where((t) => t.trim().isNotEmpty)
                      .take(4)
                      .map((tag) => _TagChip(tag: tag.trim(), theme: t))
                      .toList(),
                ),
              ],

              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),

              // ── Footer ─────────────────────────────────────
              Row(
                children: [
                  Icon(
                    Icons.person_outline_rounded,
                    size: 13,
                    color: t.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      doc.uploaderName ?? doc.uploaderEmail,
                      style: TextStyle(fontSize: 11, color: t.textMuted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.schedule_rounded, size: 12, color: t.textMuted),
                  const SizedBox(width: 3),
                  Text(
                    _formatDate(doc.uploadedAt),
                    style: TextStyle(fontSize: 11, color: t.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Open button ─────────────────────────────────
              GestureDetector(
                onTap: widget.onOpen,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 34,
                  decoration: BoxDecoration(
                    color: _hovered
                        ? accentColor.withOpacity(0.1)
                        : t.bgSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _hovered ? accentColor.withOpacity(0.4) : t.border,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isPdf
                            ? Icons.open_in_new_rounded
                            : Icons.visibility_rounded,
                        size: 13,
                        color: _hovered ? accentColor : t.textSec,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isPdf ? 'Open PDF' : 'View Markdown',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _hovered ? accentColor : t.textSec,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return DateFormat('dd MMM yyyy').format(dt.toLocal());
  }
}

// ════════════════════════════════════════════════════════════════
//  UPLOAD BOTTOM SHEET
// ════════════════════════════════════════════════════════════════
class _UploadSheet extends StatefulWidget {
  final String jwt;
  final AppTheme theme;
  final VoidCallback onUploaded;

  const _UploadSheet({
    required this.jwt,
    required this.theme,
    required this.onUploaded,
  });

  @override
  State<_UploadSheet> createState() => _UploadSheetState();
}

class _UploadSheetState extends State<_UploadSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();

  PlatformFile? _pickedFile;
  bool _uploading = false;
  String? _uploadError;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _categoryCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'md', 'markdown'],
      withData: true,
    );
    if (result != null && result.files.isNotEmpty) {
      setState(() => _pickedFile = result.files.first);
    }
  }

  Future<void> _upload() async {
    final title = _titleCtrl.text.trim();
    final category = _categoryCtrl.text.trim();

    if (title.isEmpty) {
      setState(() => _uploadError = 'Title is required.');
      return;
    }
    if (category.isEmpty) {
      setState(() => _uploadError = 'Category is required.');
      return;
    }
    if (_pickedFile == null) {
      setState(() => _uploadError = 'Please select a file.');
      return;
    }

    setState(() {
      _uploading = true;
      _uploadError = null;
    });

    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/dev-docs/upload');
      final request = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer ${widget.jwt}'
        ..fields['title'] = title
        ..fields['description'] = _descCtrl.text.trim()
        ..fields['category'] = category
        ..fields['tags'] = _tagsCtrl.text.trim();

      // Attach file
      final file = _pickedFile!;
      final ext = file.extension?.toLowerCase() ?? 'pdf';
      final mimeType = ext == 'pdf' ? 'application/pdf' : 'text/markdown';

      if (kIsWeb) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            file.bytes!,
            filename: file.name,
            contentType: MediaType.parse(mimeType),
          ),
        );
      } else {
        request.files.add(
          await http.MultipartFile.fromPath(
            'file',
            file.path!,
            filename: file.name,
            contentType: MediaType.parse(mimeType),
          ),
        );
      }

      final streamed = await request.send();
      final res = await http.Response.fromStream(streamed);

      if (res.statusCode == 200) {
        if (mounted) {
          Navigator.pop(context);
          widget.onUploaded();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Document uploaded successfully!'),
              backgroundColor: Color(0xFF2E7D32),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        final body = jsonDecode(res.body);
        setState(() {
          _uploadError = body['error'] ?? 'Upload failed.';
          _uploading = false;
        });
      }
    } catch (e) {
      setState(() {
        _uploadError = 'Error: $e';
        _uploading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.bgCard,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7C6EF7), Color(0xFFB8AFFF)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.upload_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Upload Document',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: t.textPri,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Icon(
                    Icons.close_rounded,
                    color: t.textMuted,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ── File picker ────────────────────────────────────
            GestureDetector(
              onTap: _pickFile,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _pickedFile != null
                      ? const Color(0xFF7C6EF7).withOpacity(0.08)
                      : t.bgSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _pickedFile != null
                        ? const Color(0xFF7C6EF7).withOpacity(0.5)
                        : t.border,
                    style: BorderStyle.solid,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      _pickedFile != null
                          ? Icons.check_circle_rounded
                          : Icons.cloud_upload_rounded,
                      size: 32,
                      color: _pickedFile != null
                          ? const Color(0xFF7C6EF7)
                          : t.textMuted,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _pickedFile != null
                          ? _pickedFile!.name
                          : 'Tap to select PDF or Markdown file',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _pickedFile != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: _pickedFile != null
                            ? const Color(0xFF7C6EF7)
                            : t.textMuted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (_pickedFile != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _formatBytes(_pickedFile!.size),
                        style: TextStyle(fontSize: 11, color: t.textMuted),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── Form fields ────────────────────────────────────
            _Field(label: 'Title *', ctrl: _titleCtrl, theme: t),
            const SizedBox(height: 12),
            _Field(
              label: 'Description',
              ctrl: _descCtrl,
              theme: t,
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            _Field(
              label: 'Category *',
              ctrl: _categoryCtrl,
              theme: t,
              hint: 'e.g. Auth, Backend, DevOps',
            ),
            const SizedBox(height: 12),
            _Field(
              label: 'Tags',
              ctrl: _tagsCtrl,
              theme: t,
              hint: 'e.g. jwt, otp, login  (comma separated)',
            ),

            if (_uploadError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Text(
                  _uploadError!,
                  style: const TextStyle(fontSize: 12, color: Colors.red),
                ),
              ),
            ],

            const SizedBox(height: 20),

            // ── Upload button ──────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _uploading ? null : _upload,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C6EF7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: _uploading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Upload Document',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

// ════════════════════════════════════════════════════════════════
//  SMALL WIDGETS
// ════════════════════════════════════════════════════════════════
class _Field extends StatelessWidget {
  final String label;
  final TextEditingController ctrl;
  final AppTheme theme;
  final String? hint;
  final int maxLines;

  const _Field({
    required this.label,
    required this.ctrl,
    required this.theme,
    this.hint,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: t.textSec,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: ctrl,
          maxLines: maxLines,
          style: TextStyle(fontSize: 13, color: t.textPri),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: t.textMuted, fontSize: 12),
            filled: true,
            fillColor: t.bgSurface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: BorderSide(color: t.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: BorderSide(color: t.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: AppTheme.accent1),
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryBadge extends StatelessWidget {
  final String category;
  const _CategoryBadge({required this.category});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF7C6EF7).withOpacity(0.1),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        category,
        style: const TextStyle(
          fontSize: 10,
          color: Color(0xFF7C6EF7),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  final String tag;
  final AppTheme theme;
  const _TagChip({required this.tag, required this.theme});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: theme.bgSurface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: theme.border),
      ),
      child: Text(
        '#$tag',
        style: TextStyle(fontSize: 10, color: theme.textMuted),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
//  DATA MODEL
// ════════════════════════════════════════════════════════════════
class _DocItem {
  final int id;
  final String title;
  final String? description;
  final String category;
  final String? tags;
  final String fileType;
  final String originalFileName;
  final int fileSizeBytes;
  final String uploaderEmail;
  final String? uploaderName;
  final int uploaderId;
  final DateTime uploadedAt;

  const _DocItem({
    required this.id,
    required this.title,
    this.description,
    required this.category,
    this.tags,
    required this.fileType,
    required this.originalFileName,
    required this.fileSizeBytes,
    required this.uploaderEmail,
    this.uploaderName,
    required this.uploaderId,
    required this.uploadedAt,
  });

  factory _DocItem.fromJson(Map<String, dynamic> j) => _DocItem(
    id: j['id'],
    title: j['title'],
    description: j['description'],
    category: j['category'],
    tags: j['tags'],
    fileType: j['fileType'],
    originalFileName: j['originalFileName'],
    fileSizeBytes: j['fileSizeBytes'] ?? 0,
    uploaderEmail: j['uploaderEmail'],
    uploaderName: j['uploaderName'],
    uploaderId: j['uploaderId'] ?? 0,
    uploadedAt: DateTime.parse(j['uploadedAt']),
  );
}

// ════════════════════════════════════════════════════════════════
//  HOW TO ADD DevDocs CARD TO DASHBOARD
// ════════════════════════════════════════════════════════════════
//
//  1. Add to AppType enum:
//     enum AppType { ..., developerDocs }
//
//  2. Add to _allApps:
//     _AppTile(
//       title: 'Developer Docs',
//       subtitle: 'Upload & Browse Docs',
//       badge: 'DOCS',
//       icon: Icons.description_rounded,
//       type: AppType.developerDocs,
//       palette: const _Palette(
//         gradient: [Color(0xFF7C6EF7), Color(0xFFB8AFFF)],
//         glow: Color(0x447C6EF7),
//         badgeBg: Color(0xFF1A1530),
//         badgeText: Color(0xFFB8AFFF),
//       ),
//       allowedRoles: [], // empty = visible to ALL roles
//     ),
//
//  3. In _openApp switch:
//     case AppType.developerDocs:
//       Navigator.push(context, MaterialPageRoute(
//         builder: (_) => DevDocsPage(
//           jwt: jwt,
//           currentUserEmail: email,
//           currentUserRole: role,
//         ),
//       ));
//
//  4. Import at top of dashboard_page.dart:
//     import 'dev_docs_page.dart';
//
// ════════════════════════════════════════════════════════════════
