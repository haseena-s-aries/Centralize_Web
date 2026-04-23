import 'dart:convert';
import 'package:centraliseapp/ApiConfig.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class AccessRequestsAdminPage extends StatefulWidget {
  final String jwt;
  const AccessRequestsAdminPage({super.key, required this.jwt});

  @override
  State<AccessRequestsAdminPage> createState() =>
      _AccessRequestsAdminPageState();
}

class _AccessRequestsAdminPageState extends State<AccessRequestsAdminPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<dynamic> _pending = [];
  List<dynamic> _history = [];
  bool _loading = true;
  final Map<int, bool> _processing = {};

  static const _appLabels = {
    'hiring': ('Hiring App', Color(0xFF0EA5E9)),
    'travel': ('Travel App', Color(0xFF10B981)),
    'plasma': ('Plasma', Color(0xFF16A34A)),
    'padeye': ('Calculations', Color(0xFFEC4899)),
    'emailcontacts': ('Email Extraction', Color(0xFFF59E0B)),
    'developerdocs': ('Developer Docs', Color(0xFF7C6EF7)),
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadRequests();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRequests() async {
    setState(() => _loading = true);
    try {
      final pendingResp = await http.get(
        Uri.parse(
          '${ApiConfig.baseUrl}/auth/admin/access-requests?status=Pending',
        ),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Accept': 'application/json',
        },
      );
      final historyResp = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/auth/admin/access-requests?status=All'),
        headers: {
          'Authorization': 'Bearer ${widget.jwt}',
          'Accept': 'application/json',
        },
      );
      setState(() {
        _pending = pendingResp.statusCode == 200
            ? json.decode(pendingResp.body)
            : [];
        final all = historyResp.statusCode == 200
            ? json.decode(historyResp.body) as List
            : [];
        _history = all.where((r) => r['status'] != 'Pending').toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _approveRequest(int id) async {
    setState(() => _processing[id] = true);
    final resp = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/access-requests/$id/approve'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
      },
    );
    setState(() => _processing.remove(id));
    if (resp.statusCode == 200) {
      _showToast('Request approved!', success: true);
      _loadRequests();
    } else {
      _showToast('Approval failed', success: false);
    }
  }

  Future<void> _rejectRequest(int id) async {
    setState(() => _processing[id] = true);
    final resp = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/auth/admin/access-requests/$id/reject'),
      headers: {
        'Authorization': 'Bearer ${widget.jwt}',
        'Content-Type': 'application/json',
      },
      body: json.encode({}),
    );
    setState(() => _processing.remove(id));
    if (resp.statusCode == 200) {
      _showToast('Request rejected', success: true);
      _loadRequests();
    } else {
      _showToast('Rejection failed', success: false);
    }
  }

  void _showToast(String msg, {required bool success}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              success ? Icons.check_circle_rounded : Icons.error_rounded,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(msg, style: const TextStyle(fontSize: 13))),
          ],
        ),
        backgroundColor: success
            ? const Color(0xFF10B981)
            : const Color(0xFFEF4444),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  String _initials(String name) {
    final parts = (name).trim().split(' ');
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF111827)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            const Text(
              'Access Requests',
              style: TextStyle(
                color: Color(0xFF111827),
                fontWeight: FontWeight.w700,
                fontSize: 17,
                letterSpacing: -0.3,
              ),
            ),
            if (_pending.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_pending.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF6B7280)),
            onPressed: _loadRequests,
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF6366F1),
          unselectedLabelColor: const Color(0xFF9CA3AF),
          indicatorColor: const Color(0xFF6366F1),
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
          tabs: [
            Tab(text: 'Pending (${_pending.length})'),
            Tab(text: 'History (${_history.length})'),
          ],
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF6366F1),
                strokeWidth: 2.5,
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildList(_pending, showActions: true),
                _buildList(_history, showActions: false),
              ],
            ),
    );
  }

  Widget _buildList(List<dynamic> items, {required bool showActions}) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFF0F0FE),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.inbox_rounded,
                size: 30,
                color: Color(0xFF6366F1),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'No requests here',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: Color(0xFF111827),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Nothing to review right now.',
              style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: const Color(0xFF6366F1),
      onRefresh: _loadRequests,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final r = items[i];
          final reqId = r['id'] as int;
          final userName = r['userName'] ?? 'Unknown';
          final userEmail = r['userEmail'] ?? '';
          final appKey = r['appKey'] ?? '';
          final reason = r['reason'] ?? '';
          final status = r['status'] ?? 'Pending';
          final requestedAt = r['requestedAt'] != null
              ? DateTime.tryParse(r['requestedAt'])
              : null;
          final isProcessing = _processing[reqId] == true;

          final appInfo = _appLabels[appKey];
          final appName = appInfo?.$1 ?? appKey;
          final appColor = appInfo?.$2 ?? const Color(0xFF6B7280);

          Color statusColor;
          IconData statusIcon;
          switch (status) {
            case 'Approved':
              statusColor = const Color(0xFF10B981);
              statusIcon = Icons.check_circle_rounded;
              break;
            case 'Rejected':
              statusColor = const Color(0xFFEF4444);
              statusIcon = Icons.cancel_rounded;
              break;
            default:
              statusColor = const Color(0xFFF59E0B);
              statusIcon = Icons.hourglass_top_rounded;
          }

          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFEEF0F6)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // User info row
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF7ED),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          _initials(userName),
                          style: const TextStyle(
                            color: Color(0xFFB45309),
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            userName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: Color(0xFF111827),
                            ),
                          ),
                          Text(
                            userEmail,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Status badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 12, color: statusColor),
                          const SizedBox(width: 5),
                          Text(
                            status,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF3F4F6)),
                const SizedBox(height: 12),

                // App requested
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: appColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: appColor.withOpacity(0.25)),
                      ),
                      child: Text(
                        appName,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: appColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (requestedAt != null)
                      Text(
                        '${requestedAt.day}/${requestedAt.month}/${requestedAt.year}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                  ],
                ),

                // Reason
                if (reason.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8F9FC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFEEF0F6)),
                    ),
                    child: Text(
                      '"$reason"',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF4B5563),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],

                // Action buttons — only for pending
                if (showActions) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: isProcessing
                              ? null
                              : () => _rejectRequest(reqId),
                          child: Container(
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFFECACA),
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: Color(0xFFEF4444),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Reject',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: Color(0xFFEF4444),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: GestureDetector(
                          onTap: isProcessing
                              ? null
                              : () => _approveRequest(reqId),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            height: 42,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF10B981), Color(0xFF34D399)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF10B981,
                                  ).withOpacity(0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: isProcessing
                                ? const Center(
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Approve',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                // History reviewed by
                if (!showActions && r['reviewedBy'] != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Reviewed by: ${r['reviewedBy']}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
