import 'package:flutter/material.dart';
import '../../core/bluetooth_service.dart';
import 'stitch_sheet_header.dart';

/// Live Bluetooth peer selector backed by [BluetoothService.nearbyDevicesStream].
/// Never invents placeholder/hardcoded devices when no real peers are available.
class BluetoothDevicePickerSheet extends StatefulWidget {
  final String title;
  final String actionLabel;

  const BluetoothDevicePickerSheet({
    super.key,
    required this.title,
    required this.actionLabel,
  });

  static Future<BluetoothDeviceRecord?> show(
    BuildContext context, {
    required String title,
    String actionLabel = 'Connect',
  }) {
    return showModalBottomSheet<BluetoothDeviceRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BluetoothDevicePickerSheet(
        title: title,
        actionLabel: actionLabel,
      ),
    );
  }

  @override
  State<BluetoothDevicePickerSheet> createState() =>
      _BluetoothDevicePickerSheetState();
}

class _BluetoothDevicePickerSheetState
    extends State<BluetoothDevicePickerSheet> {
  final BluetoothService _bt = BluetoothService.instance;

  @override
  void initState() {
    super.initState();
    _bt.startScan();
  }

  @override
  void dispose() {
    _bt.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.68,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: Color(0xFFE5EAF1), width: 1.0),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StitchSheetHeader(
              icon: Icons.bluetooth_searching_rounded,
              title: 'BT Peers',
              subtitle: 'Paired & nearby',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF2B66BD),
                      side: const BorderSide(color: Color(0xFFD6E4FA)),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => _bt.makeDiscoverable(),
                    child: const Text('Visible', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    tooltip: 'Rescan',
                    icon: const Icon(Icons.refresh_rounded, size: 19, color: Color(0xFF2B66BD)),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                    onPressed: () => _bt.startScan(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: StreamBuilder<List<BluetoothDeviceRecord>>(
                stream: _bt.nearbyDevicesStream,
                initialData: _bt.discoveredDevices,
                builder: (context, snapshot) {
                  final devices = snapshot.data ?? const [];
                  if (devices.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: const BoxDecoration(
                              color: Color(0xFFECF2FC),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.bluetooth_disabled_rounded,
                              color: Color(0xFF2B66BD),
                              size: 26,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No Bluetooth devices found yet',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF202B3C),
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Turn Bluetooth ON on both phones, pair them once in Android Settings, and keep PeerLink open on both.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF55647A),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2B66BD),
                              foregroundColor: Colors.white,
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () => _bt.startScan(),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Scan Again'),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: devices.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final d = devices[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.pop(context, d),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF6F8FB),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE5EAF1)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFECF2FC),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  d.isPaired
                                      ? Icons.bluetooth_connected_rounded
                                      : Icons.bluetooth_rounded,
                                  color: const Color(0xFF2B66BD),
                                  size: 19,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF202B3C),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      d.isPaired
                                          ? '${d.id} • Paired'
                                          : '${d.id} • ${d.signalStrength}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF55647A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF2B66BD),
                                  foregroundColor: Colors.white,
                                  shape: const StadiumBorder(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () => Navigator.pop(context, d),
                                child: Text(
                                  d.isPaired ? widget.actionLabel : 'Pair',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
