import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';
import '../../data/karagars_provider.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../shared/widgets/gc_ui.dart';

class AddKaragarScreen extends ConsumerStatefulWidget {
  const AddKaragarScreen({super.key});

  @override
  ConsumerState<AddKaragarScreen> createState() => _AddKaragarScreenState();
}

class _AddKaragarScreenState extends ConsumerState<AddKaragarScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _specCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _imagePicker = ImagePicker();
  String? _avatarFilename;
  Uint8List? _avatarBytes;
  String? _govtIdFilename;
  Uint8List? _govtIdBytes;
  String? _govtIdError;
  bool _obscurePassword = true;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _specCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final formIsValid = _formKey.currentState!.validate();
    if (_govtIdBytes == null || _govtIdFilename == null) {
      setState(() => _govtIdError = 'Government ID document is required');
    }
    if (!formIsValid || _govtIdBytes == null || _govtIdFilename == null) return;

    setState(() => _isSubmitting = true);
    try {
      final dio = ref.read(dioProvider);
      await dio.post('/karagars', data: FormData.fromMap({
        'name': _nameCtrl.text.trim(),
        'specialization': _specCtrl.text.trim(),
        'username': _usernameCtrl.text.trim().toLowerCase(),
        'password': _passwordCtrl.text,
        if (_phoneCtrl.text.trim().isNotEmpty) 'phone': _phoneCtrl.text.trim(),
        if (_avatarBytes != null && _avatarFilename != null)
          'avatar': MultipartFile.fromBytes(
            _avatarBytes!,
            filename: _avatarFilename!,
          ),
        'govtIdDocument': MultipartFile.fromBytes(
          _govtIdBytes!,
          filename: _govtIdFilename!,
        ),
      }));
      if (!mounted) return;
      ref.invalidate(karagarsProvider);
      gcSnack(context, 'Karagar registered successfully');
      context.pop();
    } on DioException catch (e) {
      if (!mounted) return;
      gcSnack(context, mapDioError(e).message, error: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _chooseGovtId() async {
    final source = await _chooseImageSource();
    if (source == null) return;

    try {
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        setState(() => _govtIdError = 'Selected photo is empty');
        return;
      }
      setState(() {
        _govtIdFilename = image.name;
        _govtIdBytes = bytes;
        _govtIdError = null;
      });
    } on PlatformException catch (e) {
      if (mounted) {
        gcSnack(context, e.message ?? 'Unable to select document', error: true);
      }
    }
  }

  Future<void> _chooseAvatar() async {
    final source = await _chooseImageSource();
    if (source == null) return;

    try {
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 800,
        maxHeight: 800,
      );
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        gcSnack(context, 'Selected photo is empty', error: true);
        return;
      }
      setState(() {
        _avatarFilename = image.name;
        _avatarBytes = bytes;
      });
    } on PlatformException catch (e) {
      if (mounted) {
        gcSnack(context, e.message ?? 'Unable to select profile photo',
            error: true);
      }
    }
  }

  Future<ImageSource?> _chooseImageSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GcScaffold(
      isAdmin: false,
      header: const GcPageHeader(
        title: 'Add Karagar',
        subtitle: 'Register a new craftsman',
        showBell: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const GcSectionLabel('Profile Details'),
            _avatarField(),
            _field(_nameCtrl, 'Full Name', icon: Icons.person_outline_rounded),
            _field(_phoneCtrl, 'Phone Number',
                required: false,
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone),
            _field(_specCtrl, 'Specialization',
                hint: 'e.g. Bangles & Chains', icon: Icons.diamond_outlined),
            const SizedBox(height: 6),
            const GcSectionLabel('Karagar Login'),
            _field(
              _usernameCtrl,
              'Username',
              hint: 'e.g. ramesh01',
              icon: Icons.alternate_email_rounded,
              validator: (value) {
                final username = value?.trim() ?? '';
                if (username.isEmpty) return 'Required';
                if (username.contains(' ')) return 'No spaces allowed';
                return null;
              },
            ),
            _passwordField(),
            const SizedBox(height: 6),
            const GcSectionLabel('Government ID Document (required)'),
            _govtIdField(),
            const SizedBox(height: 32),
            GcPrimaryButton(
              label: 'Register Karagar',
              icon: Icons.how_to_reg_rounded,
              loading: _isSubmitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarField() => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Row(
          children: [
            Stack(
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: GcUi.goldTint,
                    border: Border.all(color: GcUi.gold, width: 2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _avatarBytes == null
                      ? const Icon(Icons.person_rounded,
                          size: 46, color: GcUi.goldDark)
                      : Image.memory(_avatarBytes!, fit: BoxFit.cover),
                ),
                if (_avatarBytes != null)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Material(
                      color: Colors.black54,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _isSubmitting
                            ? null
                            : () => setState(() {
                                  _avatarBytes = null;
                                  _avatarFilename = null;
                                }),
                        child: const Padding(
                          padding: EdgeInsets.all(5),
                          child: Icon(Icons.close, color: Colors.white, size: 16),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Profile Photo (optional)',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: GcUi.ink)),
                  const SizedBox(height: 4),
                  const Text('Take a photo or select one from the gallery.',
                      style: TextStyle(fontSize: 12, color: GcUi.muted)),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _isSubmitting ? null : _chooseAvatar,
                    icon: Icon(_avatarBytes == null
                        ? Icons.add_a_photo_outlined
                        : Icons.edit_outlined),
                    label: Text(_avatarBytes == null ? 'Add Photo' : 'Change'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _govtIdField() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: GcUi.card(radius: 18),
              child: _govtIdBytes != null
                  ? Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(_govtIdBytes!,
                              width: double.infinity,
                              height: 160,
                              fit: BoxFit.cover),
                        ),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: GestureDetector(
                            onTap: _isSubmitting
                                ? null
                                : () => setState(() {
                                      _govtIdBytes = null;
                                      _govtIdFilename = null;
                                    }),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle),
                              child: const Icon(Icons.close,
                                  color: Colors.white, size: 16),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 8,
                          right: 8,
                          child: OutlinedButton.icon(
                            onPressed: _isSubmitting ? null : _chooseGovtId,
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Change'),
                            style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white70),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                              color: GcUi.ivory,
                              borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.badge_outlined,
                              color: GcUi.hint, size: 36),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isSubmitting ? null : _chooseGovtId,
                            icon: const Icon(Icons.upload_file_rounded),
                            label: const Text('Upload Aadhaar / PAN / Voter ID'),
                          ),
                        ),
                      ],
                    ),
            ),
            if (_govtIdError != null)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 6),
                child: Text(
                  _govtIdError!,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.error, fontSize: 12),
                ),
              ),
          ],
        ),
      );

  Widget _field(
    TextEditingController ctrl,
    String label, {
    String? hint,
    IconData? icon,
    bool required = true,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: ctrl,
          keyboardType: keyboardType,
          decoration: GcUi.input(label: label, hint: hint, icon: icon),
          validator: validator ??
              (required
                  ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
                  : null),
        ),
      );

  Widget _passwordField() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: _passwordCtrl,
          obscureText: _obscurePassword,
          decoration: GcUi.input(
            label: 'Password',
            icon: Icons.lock_outline_rounded,
            suffix: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: GcUi.muted,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          validator: (value) {
            if (value == null || value.isEmpty) return 'Required';
            if (value.length < 6) return 'Minimum 6 characters';
            return null;
          },
        ),
      );
}
