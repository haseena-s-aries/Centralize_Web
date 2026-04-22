import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'ApiConfig.dart';

class EmailContactsPage extends StatefulWidget {
  final String jwt;

  const EmailContactsPage({super.key, required this.jwt});

  @override
  State<EmailContactsPage> createState() => _EmailContactsPageState();
}

class _EmailContactsPageState extends State<EmailContactsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // ── Data ──────────────────────────────────────────────
  List<dynamic> _mails = [];
  List<dynamic> _contacts = [];
  List<dynamic> _combined = [];

  // ── Filtered lists (for search) ───────────────────────
  List<dynamic> _filteredMails = [];
  List<dynamic> _filteredContacts = [];
  List<dynamic> _filteredCombined = [];

  // ── State ─────────────────────────────────────────────
  bool _loading = true;
  String _error = '';
  String _searchQuery = '';

  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChange);
    _fetchAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onTabChange() {
    // Clear search when switching tabs
    if (_tabController.indexIsChanging) {
      _searchController.clear();
      setState(() => _searchQuery = '');
    }
  }

  // ── Auth headers ──────────────────────────────────────
  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${widget.jwt}',
  };

  // ── Fetch all 3 endpoints in parallel ─────────────────
  Future<void> _fetchAll() async {
    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      final results = await Future.wait([
        _get('/api/mails/'),
        _get('/api/contacts/'),
        _get('/api/combined/'),
      ]);

      setState(() {
        _mails = results[0];
        _contacts = results[1];
        _combined = results[2];

        _filteredMails = _mails;
        _filteredContacts = _contacts;
        _filteredCombined = _combined;

        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<List<dynamic>> _get(String path) async {
    final uri = Uri.parse('${ApiConfig.djangoUrl}$path');
    final response = await http.get(uri, headers: _headers);

    if (response.statusCode == 200) {
      final body = jsonDecode(response.body);
      return body['data'] as List<dynamic>;
    } else if (response.statusCode == 401) {
      throw Exception('Unauthorized — please login again');
    }
    throw Exception('Error ${response.statusCode} on $path');
  }

  // ── Search ────────────────────────────────────────────
  void _onSearch(String query) {
    setState(() {
      _searchQuery = query.toLowerCase();
      final tab = _tabController.index;

      if (tab == 0) {
        _filteredMails = _mails
            .where((m) => _matchMail(m, _searchQuery))
            .toList();
      } else if (tab == 1) {
        _filteredContacts = _contacts
            .where((c) => _matchContact(c, _searchQuery))
            .toList();
      } else {
        _filteredCombined = _combined
            .where((c) => _matchCombined(c, _searchQuery))
            .toList();
      }
    });
  }

  bool _matchMail(dynamic m, String q) {
    return (m['from_email'] ?? '').toLowerCase().contains(q) ||
        (m['from_name'] ?? '').toLowerCase().contains(q) ||
        (m['subject'] ?? '').toLowerCase().contains(q) ||
        (m['inbox_email'] ?? '').toLowerCase().contains(q);
  }

  bool _matchContact(dynamic c, String q) {
    return (c['inbox_mail'] ?? '').toLowerCase().contains(q) ||
        (c['name'] ?? '').toLowerCase().contains(q) ||
        (c['domain'] ?? '').toLowerCase().contains(q) ||
        (c['designation'] ?? '').toLowerCase().contains(q);
  }

  bool _matchCombined(dynamic c, String q) {
    return (c['mail_id'] ?? '').toLowerCase().contains(q) ||
        (c['name'] ?? '').toLowerCase().contains(q) ||
        (c['domain'] ?? '').toLowerCase().contains(q) ||
        (c['sources'] ?? '').toLowerCase().contains(q);
  }

  // ── Build ─────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: const Text('Email Contacts'),
        centerTitle: true,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.indigo, Colors.blueAccent],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: [
            Tab(text: 'Mails (${_mails.length})'),
            Tab(text: 'Contacts (${_contacts.length})'),
            Tab(text: 'Combined (${_combined.length})'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchAll,
            tooltip: 'Refresh',
          ),
        ],
      ),

      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error.isNotEmpty
          ? _buildError()
          : Column(
              children: [
                _buildSearchBar(),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildMailsList(),
                      _buildContactsList(),
                      _buildCombinedList(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  // ── Search bar ────────────────────────────────────────
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearch,
        decoration: InputDecoration(
          hintText: 'Search...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    _onSearch('');
                  },
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
      ),
    );
  }

  // ── Error state ───────────────────────────────────────
  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
          const SizedBox(height: 12),
          Text(_error, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _fetchAll,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  // ── Tab 1: Mails ──────────────────────────────────────
  Widget _buildMailsList() {
    if (_filteredMails.isEmpty) return _emptyState('No mails found');

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _filteredMails.length,
      itemBuilder: (context, i) {
        final m = _filteredMails[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
            leading: CircleAvatar(
              backgroundColor: Colors.indigo.shade50,
              child: Icon(Icons.email, color: Colors.indigo.shade700),
            ),
            title: Text(
              m['from_name']?.isNotEmpty == true
                  ? m['from_name']
                  : m['from_email'] ?? 'Unknown',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (m['from_email'] != null)
                  Text(m['from_email'], style: const TextStyle(fontSize: 12)),
                if (m['subject'] != null && m['subject'].isNotEmpty)
                  Text(
                    m['subject'],
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
            trailing: m['inbox_email'] != null
                ? Chip(
                    label: Text(
                      m['inbox_email'].split('@')[0],
                      style: const TextStyle(fontSize: 10),
                    ),
                    backgroundColor: Colors.indigo.shade50,
                    padding: EdgeInsets.zero,
                  )
                : null,
            onTap: () => _showMailDetail(m),
          ),
        );
      },
    );
  }

  // ── Tab 2: Contacts ───────────────────────────────────
  Widget _buildContactsList() {
    if (_filteredContacts.isEmpty) return _emptyState('No contacts found');

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _filteredContacts.length,
      itemBuilder: (context, i) {
        final c = _filteredContacts[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
            leading: CircleAvatar(
              backgroundColor: Colors.teal.shade50,
              child: Text(
                (c['name'] ?? c['inbox_mail'] ?? '?')
                    .substring(0, 1)
                    .toUpperCase(),
                style: TextStyle(
                  color: Colors.teal.shade700,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              c['name']?.isNotEmpty == true
                  ? c['name']
                  : c['inbox_mail'] ?? 'Unknown',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c['inbox_mail'] ?? '',
                  style: const TextStyle(fontSize: 12),
                ),
                if (c['designation']?.isNotEmpty == true)
                  Text(
                    c['designation'],
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
              ],
            ),
            trailing: c['country'] != null
                ? Text(
                    c['country'],
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  )
                : null,
            onTap: () => _showContactDetail(c),
          ),
        );
      },
    );
  }

  // ── Tab 3: Combined ───────────────────────────────────
  Widget _buildCombinedList() {
    if (_filteredCombined.isEmpty) return _emptyState('No combined data found');

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _filteredCombined.length,
      itemBuilder: (context, i) {
        final c = _filteredCombined[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
            leading: CircleAvatar(
              backgroundColor: Colors.purple.shade50,
              child: Icon(Icons.people, color: Colors.purple.shade700),
            ),
            title: Text(
              c['name']?.isNotEmpty == true
                  ? c['name']
                  : c['mail_id'] ?? 'Unknown',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c['mail_id'] ?? '', style: const TextStyle(fontSize: 12)),
                if (c['sources']?.isNotEmpty == true)
                  Text(
                    'Sources: ${c['sources']}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  ),
              ],
            ),
            trailing: c['domain'] != null
                ? Chip(
                    label: Text(
                      c['domain'],
                      style: const TextStyle(fontSize: 10),
                    ),
                    backgroundColor: Colors.purple.shade50,
                    padding: EdgeInsets.zero,
                  )
                : null,
            onTap: () => _showCombinedDetail(c),
          ),
        );
      },
    );
  }

  // ── Empty state ───────────────────────────────────────
  Widget _emptyState(String msg) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(msg, style: TextStyle(color: Colors.grey.shade500)),
        ],
      ),
    );
  }

  // ── Detail bottom sheets ──────────────────────────────
  void _showMailDetail(dynamic m) {
    _showDetailSheet([
      _detailRow('From', m['from_name']),
      _detailRow('From Email', m['from_email']),
      _detailRow('To', m['to_email']),
      _detailRow('CC', m['cc']),
      _detailRow('Subject', m['subject']),
      _detailRow('Date', m['date']),
      _detailRow('Designation', m['designation']),
      _detailRow('Phone', m['phone_numbers']),
      _detailRow('Country', m['country']),
      _detailRow('Inbox', m['inbox_email']),
    ]);
  }

  void _showContactDetail(dynamic c) {
    _showDetailSheet([
      _detailRow('Email', c['inbox_mail']),
      _detailRow('Name', c['name']),
      _detailRow('Domain', c['domain']),
      _detailRow('Designation', c['designation']),
      _detailRow('Country', c['country']),
      _detailRow('Phone', c['phone_numbers']),
      _detailRow('Created', c['created_at']),
    ]);
  }

  void _showCombinedDetail(dynamic c) {
    _showDetailSheet([
      _detailRow('Email', c['mail_id']),
      _detailRow('Name', c['name']),
      _detailRow('Domain', c['domain']),
      _detailRow('Designation', c['designation']),
      _detailRow('Country', c['country']),
      _detailRow('Phone', c['phone_numbers']),
      _detailRow('Sources', c['sources']),
      _detailRow('Date', c['contact_date']),
    ]);
  }

  void _showDetailSheet(List<Widget> rows) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.5,
        maxChildSize: 0.9,
        minChildSize: 0.3,
        expand: false,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            ...rows.where((w) => w is! SizedBox).toList(),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, dynamic value) {
    final text = value?.toString() ?? '';
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Colors.grey.shade600,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
