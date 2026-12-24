import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import '../../services/app_cache_service.dart';
import '../../services/cloud_sync_service.dart';
import '../../services/database_helper.dart';
import '../../theme/app_theme.dart';
import '../../theme/expressive_widgets.dart';
import '../../viewmodels/categoria_provider.dart';
import '../../viewmodels/ramo_provider.dart';
import '../../viewmodels/semestre_provider.dart';
import '../../viewmodels/settings_provider.dart';

class DataSettingsView extends ConsumerStatefulWidget {
  final bool openDriveRenewalOnStart;
  final bool embeddedInDesktop;

  const DataSettingsView({
    super.key,
    this.openDriveRenewalOnStart = false,
    this.embeddedInDesktop = false,
  });

  @override
  ConsumerState<DataSettingsView> createState() => _DataSettingsViewState();
}

class _DataSettingsViewState extends ConsumerState<DataSettingsView> {
  String _cacheSizeStr = 'Calculando...';
  CloudSyncConfig _syncConfig = const CloudSyncConfig();
  bool _isSyncBusy = false;
  String? _syncStatusMsg;

  @override
  void initState() {
    super.initState();
    _calculateCacheSize();
    _loadSyncConfig();
    if (widget.openDriveRenewalOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _openGoogleConnectDialog(
            isRenewal: true,
            expiredMessage:
                CloudSyncService.driveStatusNotifier.value.message,
          );
        }
      });
    }
  }

  Future<void> _loadSyncConfig() async {
    try {
      final cfg = await CloudSyncService.getConfig();
      await CloudSyncService.refreshStatusNotifier();
      if (mounted) {
        setState(() => _syncConfig = cfg);
      }
    } catch (_) {}
  }

  Future<void> _refreshAppStateAfterRestore() async {
    await ref.read(settingsProvider.notifier).reloadSettings();
    ref.invalidate(semestreProvider);
    ref.invalidate(ramoProvider);
    ref.invalidate(categoriaProvider);
    await _loadSyncConfig();
  }

  String _formatLastSync(String? iso) {
    if (iso == null || iso.isEmpty) return 'Aún no sincronizado';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return 'Sincronizado';
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return 'Última sinc: $d/$m $hh:$mm';
  }

  Future<void> _calculateCacheSize() async {
    try {
      final totalSize = await AppCacheService.calculateCacheSizeBytes();
      if (mounted) {
        setState(() {
          if (totalSize < 1024) {
            _cacheSizeStr = '$totalSize B';
          } else if (totalSize < 1024 * 1024) {
            _cacheSizeStr = '${(totalSize / 1024).toStringAsFixed(1)} KB';
          } else {
            _cacheSizeStr =
                '${(totalSize / (1024 * 1024)).toStringAsFixed(2)} MB';
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _cacheSizeStr = 'Desconocido');
    }
  }

  Future<void> _clearCache() async {
    try {
      await AppCacheService.clearAppCache();
      await _calculateCacheSize();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Caché limpiada correctamente.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al limpiar caché: $e')),
        );
      }
    }
  }

  // --- Primary Unified Google Drive 1-Click Connect + Folder Flow ---

  Future<void> _openGoogleConnectDialog({
    bool isRenewal = false,
    String? expiredMessage,
  }) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _GoogleDriveConnectDialog(
        initialFolderName: _syncConfig.googleDriveFolderName,
        isConnected: _syncConfig.hasGoogleDriveAuth,
        userEmail: _syncConfig.googleDriveUserEmail,
        isRenewal: isRenewal,
        expiredMessage: expiredMessage,
      ),
    );

    await _loadSyncConfig();
    if (!mounted || result == null) return;
    final folderName = _syncConfig.googleDriveFolderName;
    final msg = switch (result) {
      'connected' =>
        'Google Drive conectado. Carpeta "$folderName" lista con Respaldos y Aula USM.',
      'saved' => 'Carpeta en Google Drive actualizada a "$folderName".',
      'disconnected' => 'Cuenta de Google Drive desconectada.',
      _ => null,
    };
    if (msg != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _syncNowUnified() async {
    if (_isSyncBusy) return;
    if (!_syncConfig.hasGoogleDriveAuth) {
      await _openGoogleConnectDialog();
      return;
    }
    setState(() {
      _isSyncBusy = true;
      _syncStatusMsg = 'Sincronizando ramos, copia y archivos...';
    });
    try {
      final result = await CloudSyncService.syncAllWithGoogleDrive(
        includeAulaFiles: _syncConfig.syncAulaFiles,
      );
      await _loadSyncConfig();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.summary)),
        );
      }
    } on GoogleDriveTokenExpiredException catch (e) {
      await _loadSyncConfig();
      if (mounted) {
        await _openGoogleConnectDialog(
          isRenewal: true,
          expiredMessage: e.message,
        );
      }
    } catch (e) {
      await _loadSyncConfig();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al sincronizar: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncBusy = false;
          _syncStatusMsg = null;
        });
      }
    }
  }

  Future<void> _openRestoreAndBackupsSheet() async {
    if (!_syncConfig.hasGoogleDriveAuth) {
      await _openGoogleConnectDialog();
      return;
    }

    List<DriveBackupEntry> backups = const [];
    bool loading = true;
    String? err;

    showExpressiveModalSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          if (loading && err == null && backups.isEmpty) {
            CloudSyncService.listDriveBackups().then((list) {
              if (sheetCtx.mounted) {
                setSheetState(() {
                  backups = list;
                  loading = false;
                });
              }
            }).catchError((Object e) {
              if (sheetCtx.mounted) {
                setSheetState(() {
                  err = e.toString().replaceFirst('Exception: ', '');
                  loading = false;
                });
              }
            });
          }

          final scheme = Theme.of(sheetCtx).colorScheme;
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.7,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Restaurar y Copias de Seguridad',
                    style: Theme.of(sheetCtx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Recupera la última versión sincronizada o cualquier copia fechada de ${_syncConfig.googleDriveFolderName}/Respaldos/.',
                    style: TextStyle(
                        fontSize: 13, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      await _pullLatestFromDrive();
                    },
                    icon: const Icon(Icons.cloud_download_rounded, size: 18),
                    label: const Text('Restaurar última versión en la nube'),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Copias anteriores en Google Drive',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (err != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(err!, style: TextStyle(color: scheme.error)),
                    )
                  else if (backups.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Aún no hay copias fechadas. Usa "Sincronizar Ahora" para crear la primera.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: backups.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (_, idx) {
                          final b = backups[idx];
                          final dt = b.modifiedTime?.toLocal();
                          final sub = dt != null
                              ? '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
                              : 'Copia en Drive';
                          return Material(
                            color: scheme.surfaceContainerHigh
                                .withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(14),
                            child: ListTile(
                              leading: const TonalIconBadge(
                                icon: Icons.history_rounded,
                                size: 38,
                              ),
                              title: Text(
                                b.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13.5),
                              ),
                              subtitle: Text(sub),
                              trailing: FilledButton.tonal(
                                onPressed: () async {
                                  Navigator.pop(sheetCtx);
                                  await _restoreSpecificBackup(b);
                                },
                                child: const Text('Restaurar'),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _pullLatestFromDrive() async {
    if (_isSyncBusy) return;
    setState(() {
      _isSyncBusy = true;
      _syncStatusMsg = 'Descargando última versión de Google Drive...';
    });
    try {
      await CloudSyncService.downloadFromGoogleDrive();
      await _refreshAppStateAfterRestore();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Datos y apariencia restaurados desde Google Drive.')),
        );
      }
    } on GoogleDriveTokenExpiredException catch (e) {
      await _loadSyncConfig();
      if (mounted) {
        await _openGoogleConnectDialog(
          isRenewal: true,
          expiredMessage: e.message,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al restaurar: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncBusy = false;
          _syncStatusMsg = null;
        });
      }
    }
  }

  Future<void> _restoreSpecificBackup(DriveBackupEntry entry) async {
    if (_isSyncBusy) return;
    setState(() {
      _isSyncBusy = true;
      _syncStatusMsg = 'Restaurando ${entry.name}...';
    });
    try {
      await CloudSyncService.restoreDriveBackup(entry.id);
      await _refreshAppStateAfterRestore();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Copia ${entry.name} restaurada.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al restaurar copia: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncBusy = false;
          _syncStatusMsg = null;
        });
      }
    }
  }

  // --- Secondary / Advanced Options ---

  Future<void> _pickSyncFolder() async {
    try {
      final selected = await FilePicker.getDirectoryPath(
        dialogTitle: 'Selecciona carpeta sincronizada (Drive / OneDrive / Local)',
      );
      if (selected == null || selected.trim().isEmpty || selected.trim() == '/') {
        return;
      }
      await CloudSyncService.setFolderPath(selected);
      await _loadSyncConfig();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Carpeta vinculada: $selected')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al seleccionar carpeta: $e')),
        );
      }
    }
  }

  Future<void> _exportPortableBundle() async {
    try {
      final bundle = await CloudSyncService.buildSyncBundle();
      final jsonStr = const JsonEncoder.withIndent('  ').convert(bundle);
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));

      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        final target = await FilePicker.saveFile(
          dialogTitle: 'Guardar Paquete de Sincronización',
          fileName: CloudSyncService.bundleFileName,
          bytes: bytes,
        );
        if (target != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Paquete guardado en $target')),
          );
        }
        return;
      }

      final dir = await AppCacheService.getCacheDirectory();
      final tempFile = File(p.join(dir.path, CloudSyncService.bundleFileName));
      await tempFile.writeAsBytes(bytes);
      await Share.shareXFiles(
        [XFile(tempFile.path)],
        text: 'Paquete completo NotasApp (datos + ajustes)',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al exportar paquete JSON: $e')),
        );
      }
    }
  }

  Future<void> _exportBackup() async {
    try {
      final path = await DatabaseHelper.instance.exportDatabase();
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        final bytes = await File(path).readAsBytes();
        final savedPath = await FilePicker.saveFile(
          dialogTitle: 'Guardar Copia SQLite (.db)',
          fileName: 'NotasDB_backup.db',
          bytes: bytes,
        );
        if (savedPath != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Copia guardada en $savedPath')),
          );
        }
        return;
      }
      await Share.shareXFiles([XFile(path)],
          text: 'Copia de Seguridad de NotasApp');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al exportar: $e')),
        );
      }
    }
  }

  Future<void> _importBackup() async {
    try {
      final result = await FilePicker.pickFiles();
      final filePath = result?.files.single.path;
      if (filePath == null) return;
      if (filePath.toLowerCase().endsWith('.json')) {
        final raw = await File(filePath).readAsString(encoding: utf8);
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        await CloudSyncService.applySyncBundle(decoded);
      } else {
        await DatabaseHelper.instance.importDatabase(filePath);
      }
      await _refreshAppStateAfterRestore();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copia restaurada y aplicada en vivo.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al importar: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final tokens = context.visualTokens;
    final scheme = Theme.of(context).colorScheme;
    final topInset = widget.embeddedInDesktop
        ? 8.0
        : MediaQuery.paddingOf(context).top + kToolbarHeight + 8;
    final bottomInset =
        widget.embeddedInDesktop ? 24.0 : MediaQuery.viewPaddingOf(context).bottom + 28;

    final body = ListView(
      padding: EdgeInsets.fromLTRB(0, topInset, 0, bottomInset),
      children: [
        const ExpressiveSectionHeader(
          title: 'Google Drive — Nube Unificada',
        ),
        ExpressiveGroupedSection(
          children: [
            ValueListenableBuilder<DriveSyncStatus>(
              valueListenable: CloudSyncService.driveStatusNotifier,
              builder: (context, driveStatus, _) {
                final (pillLabel, pillBg, pillFg, pillIcon) =
                    switch (driveStatus.state) {
                  DriveSyncState.unconfigured => (
                      'Sin conectar',
                      scheme.surfaceContainerHighest,
                      scheme.onSurfaceVariant,
                      Icons.cloud_queue_rounded,
                    ),
                  DriveSyncState.syncing => (
                      'Sincronizando...',
                      tokens.accentContainer,
                      tokens.onAccentContainer,
                      Icons.cloud_sync_rounded,
                    ),
                  DriveSyncState.synced => (
                      driveStatus.lastSyncIso != null
                          ? 'Sincronizado'
                          : 'Conectado',
                      Colors.green.withValues(alpha: 0.16),
                      scheme.brightness == Brightness.dark
                          ? Colors.greenAccent.shade200
                          : Colors.green.shade800,
                      Icons.cloud_done_rounded,
                    ),
                  DriveSyncState.tokenExpired => (
                      'Sesión expirada',
                      scheme.errorContainer,
                      scheme.onErrorContainer,
                      Icons.cloud_off_rounded,
                    ),
                  DriveSyncState.error => (
                      'Revisar',
                      Colors.amber.withValues(alpha: 0.2),
                      scheme.brightness == Brightness.dark
                          ? Colors.amberAccent.shade100
                          : Colors.amber.shade900,
                      Icons.warning_amber_rounded,
                    ),
                };

                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          TonalIconBadge(
                            icon: Icons.add_to_drive_rounded,
                            color: driveStatus.isExpired
                                ? scheme.error
                                : tokens.accentColor,
                            size: 46,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Carpeta: ${_syncConfig.googleDriveFolderName}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: pillBg,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(pillIcon, size: 12.5, color: pillFg),
                                          const SizedBox(width: 4),
                                          Text(
                                            pillLabel,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: pillFg,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _syncConfig.hasGoogleDriveAuth
                                      ? '${_syncConfig.googleDriveUserEmail ?? 'Google Drive'} · ${_formatLastSync(_syncConfig.lastSyncIso)}'
                                      : 'Sincroniza Ramos, Aula USM y copias de seguridad entre Android y PC.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // 3 clear action buttons
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: _isSyncBusy
                                ? null
                                : () => _openGoogleConnectDialog(
                                      isRenewal: driveStatus.isExpired,
                                      expiredMessage: driveStatus.message,
                                    ),
                            icon: Icon(
                              _syncConfig.hasGoogleDriveAuth
                                  ? Icons.manage_accounts_rounded
                                  : Icons.login_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _syncConfig.hasGoogleDriveAuth
                                  ? 'Cuenta y Carpeta'
                                  : 'Conectar con Google',
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: _isSyncBusy ? null : _syncNowUnified,
                            icon: const Icon(Icons.sync_rounded, size: 18),
                            label: const Text('Sincronizar Ahora'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _isSyncBusy
                                ? null
                                : _openRestoreAndBackupsSheet,
                            icon: const Icon(Icons.history_rounded, size: 18),
                            label: const Text('Restaurar y Copias'),
                          ),
                        ],
                      ),
                      if (_isSyncBusy) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(minHeight: 3),
                        if (_syncStatusMsg != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _syncStatusMsg!,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                );
              },
            ),
            SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: const Text('Sincronización automática',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Guarda cambios automáticamente en la nube'),
              value: _syncConfig.autoSyncEnabled,
              onChanged: (val) async {
                await CloudSyncService.setAutoSyncEnabled(val);
                await _loadSyncConfig();
                if (val) CloudSyncService.scheduleAutoSync();
              },
            ),
            SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              title: const Text('Incluir archivos de Aula USM en Drive',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                'Respalda en ${_syncConfig.googleDriveFolderName}/Aula USM/ (hasta 25 MB c/u)',
              ),
              value: _syncConfig.syncAulaFiles,
              onChanged: (val) async {
                await CloudSyncService.setSyncAulaFilesEnabled(val);
                await _loadSyncConfig();
              },
            ),
          ],
        ),

        const ExpressiveSectionHeader(title: 'Escala de Notas'),
        ExpressiveGroupedSection(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment<String>(
                          value: '0 a 100',
                          label: Text('0 al 100 (mín. 55)'),
                        ),
                        ButtonSegment<String>(
                          value: '1 a 7',
                          label: Text('1 al 7 (mín. 4.0)'),
                        ),
                      ],
                      selected: {settings.escalaNotas},
                      onSelectionChanged: (sel) {
                        AppHaptics.selection(context);
                        ref
                            .read(settingsProvider.notifier)
                            .setEscalaNotas(sel.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(tokens.cardRadius),
            clipBehavior: Clip.antiAlias,
            child: Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: TonalIconBadge(
                  icon: Icons.folder_copy_rounded,
                  color: tokens.accentColor,
                ),
                title: const Text(
                  'Respaldo local y mantenimiento',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Exportar/importar .json o .db, carpeta local y caché ($_cacheSizeStr)',
                  style: TextStyle(
                      fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
                children: [
                  ListTile(
                    leading: const Icon(Icons.data_object_rounded),
                    title: const Text('Exportar Paquete (.json)',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: _exportPortableBundle,
                  ),
                  ListTile(
                    leading: const Icon(Icons.upload_file_rounded),
                    title: const Text('Exportar Base SQLite (.db)',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: _exportBackup,
                  ),
                  ListTile(
                    leading: const Icon(Icons.download_rounded),
                    title: const Text('Importar Datos (.json o .db)',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: _importBackup,
                  ),
                  ListTile(
                    leading: const Icon(Icons.cleaning_services_rounded),
                    title: const Text('Limpiar Caché',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('Temporales: $_cacheSizeStr'),
                    onTap: _clearCache,
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.folder_shared_rounded),
                    title: const Text('Carpeta Sincronizada (Drive / OneDrive)',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      _syncConfig.hasFolder
                          ? _syncConfig.folderPath!
                          : 'Vincular una carpeta local de nube',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: _pickSyncFolder,
                    trailing: _syncConfig.hasFolder
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () async {
                              await CloudSyncService.setFolderPath(null);
                              await _loadSyncConfig();
                            },
                          )
                        : null,
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.embeddedInDesktop) {
      return body;
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: scheme.surface,
      appBar: const FrostedAppBar(title: Text('Datos y Almacenamiento')),
      body: body,
    );
  }
}

class _GoogleDriveConnectDialog extends StatefulWidget {
  final String initialFolderName;
  final bool isConnected;
  final String? userEmail;
  final bool isRenewal;
  final String? expiredMessage;

  const _GoogleDriveConnectDialog({
    required this.initialFolderName,
    required this.isConnected,
    this.userEmail,
    this.isRenewal = false,
    this.expiredMessage,
  });

  @override
  State<_GoogleDriveConnectDialog> createState() =>
      _GoogleDriveConnectDialogState();
}

class _GoogleDriveConnectDialogState extends State<_GoogleDriveConnectDialog> {
  late final TextEditingController _folderCtrl;
  bool _busy = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _folderCtrl = TextEditingController(text: widget.initialFolderName);
  }

  @override
  void dispose() {
    _folderCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectGoogle() async {
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      await CloudSyncService.connectGoogleAccount(
        folderName: _folderCtrl.text,
      );
      if (!mounted) return;
      Navigator.pop(context, 'connected');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMsg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _saveFolderOnly() async {
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      final previous = CloudSyncService.sanitizeDriveFolderName(
        widget.initialFolderName,
      );
      final updated = await CloudSyncService.setDriveFolderName(
        _folderCtrl.text,
      );
      if (updated != previous && widget.isConnected && !widget.isRenewal) {
        final token = await CloudSyncService.refreshGoogleDriveAccessToken();
        await CloudSyncService.ensureDriveWorkspaceFolders(token);
      }
      if (!mounted) return;
      Navigator.pop(context, 'saved');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMsg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _switchAccount() async {
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      await CloudSyncService.disconnectGoogleAccount();
      await CloudSyncService.connectGoogleAccount(
        folderName: _folderCtrl.text,
      );
      if (!mounted) return;
      Navigator.pop(context, 'connected');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMsg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _disconnect() async {
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      await CloudSyncService.disconnectGoogleAccount();
      if (!mounted) return;
      Navigator.pop(context, 'disconnected');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errorMsg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showConnectPrimary = !widget.isConnected || widget.isRenewal;
    final sanitizedPreview = CloudSyncService.sanitizeDriveFolderName(
      _folderCtrl.text,
    );

    return AlertDialog(
      title: Text(
        widget.isRenewal
            ? 'Renovar conexión con Google'
            : (widget.isConnected
                ? 'Cuenta y carpeta de Google Drive'
                : 'Conectar con Google'),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.isRenewal) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    widget.expiredMessage ??
                        'Tu sesión de Google Drive expiró. Elige tu cuenta nuevamente para seguir sincronizando.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onErrorContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (widget.isConnected && !widget.isRenewal) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_user_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.userEmail?.isNotEmpty == true
                              ? widget.userEmail!
                              : 'Cuenta de Google conectada',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              TextField(
                controller: _folderCtrl,
                enabled: !_busy,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Nombre de la carpeta en Google Drive',
                  hintText: CloudSyncService.driveVaultName,
                  prefixIcon: const Icon(Icons.folder_rounded),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'NotasApp guardará tus ramos, copias y archivos de Aula USM en:\n'
                '$sanitizedPreview/  ·  $sanitizedPreview/Respaldos/  ·  $sanitizedPreview/Aula USM/',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              if (showConnectPrimary) ...[
                FilledButton.icon(
                  onPressed: _busy ? null : _connectGoogle,
                  icon: const Icon(Icons.account_circle_rounded, size: 19),
                  label: const Text('Conectar con Google'),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: _busy ? null : _saveFolderOnly,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('Guardar carpeta'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _switchAccount,
                  icon: const Icon(Icons.switch_account_rounded, size: 18),
                  label: const Text('Cambiar cuenta'),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(minHeight: 3),
              ],
              if (_errorMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMsg!,
                  style: TextStyle(color: scheme.error, fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (widget.isConnected)
          TextButton(
            onPressed: _busy ? null : _disconnect,
            child: const Text('Desconectar'),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
