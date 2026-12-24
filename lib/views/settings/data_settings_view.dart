import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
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

  // --- Primary Unified Google Drive 3-Button Flow ---

  Future<void> _openGoogleConnectDialog({
    bool isRenewal = false,
    String? expiredMessage,
  }) async {
    final clientIdCtrl = TextEditingController(
      text: (_syncConfig.googleDriveClientId?.isNotEmpty == true)
          ? _syncConfig.googleDriveClientId!
          : CloudSyncService.defaultGoogleOAuthClientId,
    );
    final clientSecretCtrl = TextEditingController(
      text: (_syncConfig.googleDriveClientSecret?.isNotEmpty == true)
          ? _syncConfig.googleDriveClientSecret!
          : CloudSyncService.defaultGoogleOAuthClientSecret,
    );
    final tokenCtrl = TextEditingController(
      text: isRenewal ? '' : (_syncConfig.googleDriveRefreshToken ?? ''),
    );

    int tabIndex = 0; // 0: Google Cloud 1-Click, 1: Token rápido (ogd)
    bool busy = false;
    String? errorMsg;

    final connected = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final scheme = Theme.of(dialogCtx).colorScheme;
          return AlertDialog(
            title: Text(
              isRenewal
                  ? 'Renovar conexión con Google Drive'
                  : 'Conectar Google Drive',
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isRenewal) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          expiredMessage ??
                              'Tu sesión de Google Drive expiró. Vuelve a iniciar sesión para seguir sincronizando.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      'Crea automáticamente tu carpeta unificada en Drive:\n'
                      'NotasApp/  ·  Respaldos/  ·  Aula USM/',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment<int>(
                          value: 0,
                          label: Text('Google Cloud'),
                        ),
                        ButtonSegment<int>(
                          value: 1,
                          label: Text('Token rápido'),
                        ),
                      ],
                      selected: {tabIndex},
                      onSelectionChanged: busy
                          ? null
                          : (sel) => setDialogState(() {
                                tabIndex = sel.first;
                                errorMsg = null;
                              }),
                    ),
                    const SizedBox(height: 14),
                    if (tabIndex == 0) ...[
                      TextField(
                        controller: clientIdCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Client ID (Google Cloud Console)',
                          hintText: 'xxxx.apps.googleusercontent.com',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: clientSecretCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Client Secret (opcional en app escritorio)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(
                          '¿Cómo obtenerlo en 3 pasos?',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              '1. Entra a Google Cloud Console y activa "Google Drive API".\n'
                              '2. En Credenciales, crea un ID de cliente OAuth de tipo "App de escritorio".\n'
                              '3. Pega el Client ID aquí y presiona "Iniciar sesión con Google".',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                setDialogState(() {
                                  busy = true;
                                  errorMsg = null;
                                });
                                try {
                                  await CloudSyncService
                                      .startGoogleCloudOAuthLogin(
                                    clientId: clientIdCtrl.text.trim(),
                                    clientSecret: clientSecretCtrl.text.trim(),
                                  );
                                  if (dialogCtx.mounted) {
                                    Navigator.pop(dialogCtx, true);
                                  }
                                } catch (e) {
                                  setDialogState(() {
                                    busy = false;
                                    errorMsg = e
                                        .toString()
                                        .replaceFirst('Exception: ', '');
                                  });
                                }
                              },
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Iniciar sesión con Google'),
                      ),
                    ] else ...[
                      OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                final uri = Uri.parse(
                                    CloudSyncService.ogdAuthPortalUrl);
                                final ok = await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                                if (!ok) {
                                  await Clipboard.setData(const ClipboardData(
                                      text: CloudSyncService.ogdAuthPortalUrl));
                                  setDialogState(() {
                                    errorMsg =
                                        'Enlace copiado: ${CloudSyncService.ogdAuthPortalUrl}';
                                  });
                                }
                              },
                        icon: const Icon(Icons.open_in_browser_rounded,
                            size: 18),
                        label: const Text('1. Abrir portal de acceso (ogd)'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: tokenCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: '2. Pega tu Refresh Token',
                          hintText: '1//0...',
                          suffixIcon: IconButton(
                            tooltip: 'Pegar',
                            icon: const Icon(Icons.content_paste_rounded),
                            onPressed: () async {
                              final clip =
                                  await Clipboard.getData('text/plain');
                              final pasted = clip?.text?.trim() ?? '';
                              if (pasted.isNotEmpty) {
                                tokenCtrl.text = pasted;
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                final raw = tokenCtrl.text.trim();
                                if (raw.isEmpty) {
                                  setDialogState(() => errorMsg =
                                      'Pega tu Refresh Token antes de guardar.');
                                  return;
                                }
                                setDialogState(() {
                                  busy = true;
                                  errorMsg = null;
                                });
                                try {
                                  await CloudSyncService
                                      .setGoogleDriveCredentials(
                                    refreshToken: raw,
                                    clientId: '',
                                    clientSecret: '',
                                    tokenUrl: '',
                                  );
                                  final token = await CloudSyncService
                                      .refreshGoogleDriveAccessToken();
                                  await CloudSyncService
                                      .ensureDriveWorkspaceFolders(token);
                                  if (dialogCtx.mounted) {
                                    Navigator.pop(dialogCtx, true);
                                  }
                                } catch (e) {
                                  setDialogState(() {
                                    busy = false;
                                    errorMsg = e
                                        .toString()
                                        .replaceFirst('Exception: ', '');
                                  });
                                }
                              },
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Conectar y Guardar'),
                      ),
                    ],
                    if (busy) ...[
                      const SizedBox(height: 12),
                      const LinearProgressIndicator(minHeight: 3),
                    ],
                    if (errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorMsg!,
                        style: TextStyle(color: scheme.error, fontSize: 12.5),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              if (_syncConfig.hasGoogleDriveAuth)
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          await CloudSyncService.setGoogleDriveCredentials(
                            refreshToken: null,
                            clientId: '',
                            clientSecret: '',
                            tokenUrl: '',
                          );
                          if (dialogCtx.mounted) {
                            Navigator.pop(dialogCtx, false);
                          }
                        },
                  child: const Text('Desconectar'),
                ),
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(dialogCtx, false),
                child: const Text('Cerrar'),
              ),
            ],
          );
        },
      ),
    );

    clientIdCtrl.dispose();
    clientSecretCtrl.dispose();
    tokenCtrl.dispose();

    await _loadSyncConfig();
    if (connected == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Google Drive conectado. Carpetas NotasApp, Respaldos y Aula USM listas.',
          ),
        ),
      );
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
                    'Recupera la última versión sincronizada o cualquier copia fechada de NotasApp/Respaldos/.',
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

  Future<void> _openGithubSyncSetupDialog() async {
    final tokenController =
        TextEditingController(text: _syncConfig.githubToken ?? '');
    final gistIdController =
        TextEditingController(text: _syncConfig.gistId ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('GitHub Gist Privado'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: tokenController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Token Personal de GitHub (scope: gist)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: gistIdController,
                decoration: const InputDecoration(
                  labelText: 'ID del Gist (opcional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (_syncConfig.hasGistAuth)
            TextButton(
              onPressed: () async {
                await CloudSyncService.setGithubCredentials(
                    token: null, gistId: '');
                if (context.mounted) Navigator.pop(context, false);
              },
              child: const Text('Desconectar'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              await CloudSyncService.setGithubCredentials(
                token: tokenController.text.trim(),
                gistId: gistIdController.text.trim(),
              );
              if (context.mounted) Navigator.pop(context, true);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    tokenController.dispose();
    gistIdController.dispose();
    await _loadSyncConfig();
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Credenciales de GitHub Gist guardadas.')),
      );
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
                                    const Flexible(
                                      child: Text(
                                        'Tu carpeta NotasApp',
                                        style: TextStyle(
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
                                  ? 'Cuenta Google'
                                  : 'Conectar Google',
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
              subtitle: const Text('Respalda en NotasApp/Aula USM/ (hasta 25 MB c/u)'),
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
                  'Opciones avanzadas y respaldo local',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Exportar/importar .json o .db, caché ($_cacheSizeStr) y otros métodos',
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
                  ListTile(
                    leading: const Icon(Icons.code_rounded),
                    title: const Text('GitHub Gist Privado',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      _syncConfig.hasGistAuth ? 'Conectado' : 'Sin configurar',
                    ),
                    onTap: _openGithubSyncSetupDialog,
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
