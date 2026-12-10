import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../models/sticky_note.dart';
import '../models/member.dart';
import '../services/storage_service.dart';
import '../services/cloud_sync_service.dart';
import '../theme/app_theme.dart';

class DrawnLine {
  final List<Offset> points;
  final Color color;
  final double width;

  DrawnLine({required this.points, required this.color, required this.width});
}

class WhiteboardScreen extends StatefulWidget {
  final StorageService storage;
  final String? activeMemberId;

  const WhiteboardScreen({super.key, required this.storage, this.activeMemberId});

  @override
  State<WhiteboardScreen> createState() => _WhiteboardScreenState();
}

class _WhiteboardScreenState extends State<WhiteboardScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late List<StickyNote> _notes;
  late List<Member> _members;

  final List<DrawnLine> _lines = [];
  Color _selectedColor = AppTheme.electricPurple;
  final double _strokeWidth = 3.0;

  final List<Color> _penColors = [
    AppTheme.electricPurple,
    AppTheme.emeraldGreen,
    AppTheme.royalBlue,
    AppTheme.warmAmber,
    AppTheme.neonCyan,
    AppTheme.neonRose,
    Colors.white,
  ];

  final List<int> _notePastelColors = [
    0xFF1F1D2B, // Dark Purple
    0xFF1A2621, // Dark Emerald
    0xFF1B2232, // Dark Navy
    0xFF2A2315, // Dark Amber
    0xFF281C24, // Dark Rose
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _load();
    widget.storage.addListener(_load);
  }

  @override
  void dispose() {
    widget.storage.removeListener(_load);
    _tabController.dispose();
    super.dispose();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _notes = widget.storage.getStickyNotes();
      _members = widget.storage.getMembers();
    });
  }

  Future<void> _deleteNote(String id) async {
    final confirmed = await AppTheme.confirmDelete(
      context,
      title: 'Delete Notice',
      message: 'Are you sure you want to remove this accommodation notice?',
    );
    if (!confirmed) return;
    await widget.storage.deleteStickyNote(id);
    CloudSyncService().syncNow(widget.storage, pushFirst: true);
    _load();
  }

  void _openAddNoteDialog() {
    final textController = TextEditingController();
    int chosenColor = _notePastelColors.first;
    final isDark = AppTheme.isDark(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              top: false,
              bottom: true,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 24,
                  bottom: MediaQuery.viewInsetsOf(context).bottom +
                      MediaQuery.viewPaddingOf(context).bottom +
                      24,
                ),
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'New Notice / Sticky Note',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: textController,
                    maxLines: 4,
                    style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                    decoration: InputDecoration(
                      hintText: 'Write a notice for all accommodation members...',
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Note Color:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 8),
                  Row(
                    children: _notePastelColors.map((c) {
                      final isSelected = chosenColor == c;
                      return GestureDetector(
                        onTap: () => setModalState(() => chosenColor = c),
                        child: Container(
                          margin: const EdgeInsets.only(right: 10),
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected ? AppTheme.electricPurple : AppTheme.borderColor(context),
                              width: isSelected ? 2.5 : 1,
                            ),
                          ),
                          child: isSelected ? const Icon(Icons.check, size: 18, color: Colors.white) : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.electricPurple),
                      onPressed: () async {
                        final text = textController.text.trim();
                        if (text.isEmpty) return;

                        final note = StickyNote(
                          id: const Uuid().v4(),
                          text: text,
                          colorValue: chosenColor,
                          authorMemberId: widget.activeMemberId,
                        );

                        final updated = [note, ..._notes];
                        await widget.storage.saveStickyNotes(updated);
                        CloudSyncService().syncNow(widget.storage, pushFirst: true);
                        _load();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Post Notice', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        titleSpacing: 8,
        backgroundColor: AppTheme.bg(context),
        title: Text(
          'Noticeboard & Canvas',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ListenableBuilder(
              listenable: CloudSyncService(),
              builder: (context, _) {
                final isSyncing = CloudSyncService().state == CloudSyncState.syncing;
                final isOffline = CloudSyncService().state == CloudSyncState.offline;
                return SizedBox(
                  width: 34,
                  height: 36,
                  child: IconButton(
                    tooltip: isSyncing ? 'Syncing notices...' : 'Sync Noticeboard',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    splashRadius: 18,
                    icon: isSyncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: AppTheme.electricPurple),
                          )
                        : Icon(
                            isOffline ? Icons.cloud_off_rounded : Icons.cloud_done_rounded,
                            color: isOffline ? AppTheme.mutedSlate : AppTheme.electricPurple,
                            size: 20,
                          ),
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      await CloudSyncService().syncNow(widget.storage);
                      _load();
                    },
                  ),
                );
              },
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.electricPurple,
          unselectedLabelColor: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
          indicatorColor: AppTheme.electricPurple,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, fontSize: 13),
          tabs: const [
            Tab(text: 'Sticky Notices', icon: Icon(Icons.sticky_note_2_outlined)),
            Tab(text: 'Drawing Canvas', icon: Icon(Icons.brush_outlined)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _buildStickyNotesView(),
          _buildDrawingCanvasView(),
        ],
      ),
    );
  }

  Widget _buildStickyNotesView() {
    final isDark = AppTheme.isDark(context);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.electricPurple,
        onPressed: _openAddNoteDialog,
        icon: const Icon(Icons.note_add_rounded, color: Colors.white),
        label: const Text('Add Notice', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.bold, color: Colors.white)),
      ),
      body: _notes.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppTheme.neonBadge(
                    icon: Icons.campaign_rounded,
                    color: AppTheme.warmAmber,
                    size: 60,
                    iconSize: 32,
                  ),
                  const SizedBox(height: 14),
                  const Text('No notices posted yet.', style: TextStyle(fontFamily: 'Poppins', color: AppTheme.mutedSlate)),
                ],
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 0.95,
              ),
              itemCount: _notes.length,
              itemBuilder: (context, index) {
                final note = _notes[index];
                final author = _members.firstWhere(
                  (m) => m.id == note.authorMemberId,
                  orElse: () => _members.first,
                );

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Color(note.colorValue),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            author.name,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.electricPurple),
                          ),
                          InkWell(
                            onTap: () => _deleteNote(note.id),
                            child: const Icon(Icons.close_rounded, size: 16, color: AppTheme.mutedSlate),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: SingleChildScrollView(
                          child: Text(
                            note.text,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              height: 1.4,
                              color: isDark ? Colors.white : const Color(0xFF1D3B2B),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildDrawingCanvasView() {
    return Column(
      children: [
        // Toolbar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.surfaceColor(context),
            border: Border(bottom: BorderSide(color: AppTheme.borderColor(context))),
          ),
          child: Row(
            children: [
              ..._penColors.map((c) {
                final isSel = _selectedColor == c;
                return GestureDetector(
                  onTap: () => setState(() => _selectedColor = c),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: isSel ? Border.all(color: AppTheme.electricPurple, width: 2.5) : null,
                    ),
                  ),
                );
              }),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.undo_rounded, size: 20),
                onPressed: _lines.isNotEmpty ? () => setState(() => _lines.removeLast()) : null,
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                onPressed: _lines.isNotEmpty ? () => setState(() => _lines.clear()) : null,
              ),
            ],
          ),
        ),

        // Drawing Area
        Expanded(
          child: GestureDetector(
            onPanStart: (details) {
              setState(() {
                _lines.add(DrawnLine(
                  points: [details.localPosition],
                  color: _selectedColor,
                  width: _strokeWidth,
                ));
              });
            },
            onPanUpdate: (details) {
              setState(() {
                if (_lines.isNotEmpty) {
                  _lines.last.points.add(details.localPosition);
                }
              });
            },
            child: CustomPaint(
              painter: _CanvasPainter(lines: _lines),
              size: Size.infinite,
            ),
          ),
        ),
      ],
    );
  }
}

class _CanvasPainter extends CustomPainter {
  final List<DrawnLine> lines;

  _CanvasPainter({required this.lines});

  @override
  void paint(Canvas canvas, Size size) {
    for (final line in lines) {
      final paint = Paint()
        ..color = line.color
        ..strokeWidth = line.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (line.points.length > 1) {
        for (int i = 0; i < line.points.length - 1; i++) {
          canvas.drawLine(line.points[i], line.points[i + 1], paint);
        }
      } else if (line.points.isNotEmpty) {
        canvas.drawCircle(line.points.first, line.width / 2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter oldDelegate) => true;
}
