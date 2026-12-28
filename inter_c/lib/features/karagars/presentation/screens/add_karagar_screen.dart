import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';
import '../../data/karagars_provider.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../shared/widgets/gc_ui.dart';
import '../utils/karagar_profile_picture.dart';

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
  bool _obscurePassword = true;
  String? _profilePictureFilename;
  Uint8List? _profilePictureBytes;
  String? _profilePictureError;
  String? _govtIdFilename;
  Uint8List? _govtIdBytes;
  String? _govtIdError;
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
    final profilePictureBytes = _profilePictureBytes;
    final profilePictureFilename = _profilePictureFilename;
    final govtIdBytes = _govtIdBytes;
    final govtIdFilename = _govtIdFilename;
    if (profilePictureFilename == null || profilePictureBytes == null) {
      setState(() => _profilePictureError = 'A profile picture is required');
    }
    if (govtIdFilename == null || govtIdBytes == null) {
      setState(() => _govtIdError = 'Government ID document is required');
    }
    if (!formIsValid ||
        profilePictureFilename == null ||
        profilePictureBytes == null ||
        govtIdFilename == null ||
        govtIdBytes == null) {
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final dio = ref.read(dioProvider);
      await dio.post('/karagars',
          data: FormData.fromMap({
            'name': _nameCtrl.text.trim(),
            'specialization': _specCtrl.text.trim(),
            'username': _usernameCtrl.text.trim().toLowerCase(),
            'password': _passwordCtrl.text,
            if (_phoneCtrl.text.trim().isNotEmpty)
              'phone': _phoneCtrl.text.trim(),
            'avatar': MultipartFile.fromBytes(
              profilePictureBytes,
              filename: profilePictureFilename,
            ),
            'govtIdDocument': MultipartFile.fromBytes(
              govtIdBytes,
              filename: govtIdFilename,
            ),
          }));
      if (!mounted) return;
      ref.invalidate(karagarsProvider);
      gcSnack(context, 'Karagar registered successfully');
      context.pop();
    } on DioException catch (e, stackTrace) {
      debugPrint('Karagar registration request failed.');
      debugPrint('Request: ${e.requestOptions.method} ${e.requestOptions.uri}');
      debugPrint('Dio error type: ${e.type}');
      debugPrint('Dio message: ${e.message ?? '<none>'}');
      debugPrint('Underlying error: ${e.error ?? '<none>'}');
      debugPrint('HTTP status: ${e.response?.statusCode ?? '<no response>'}');
      debugPrint(
          'HTTP status message: ${e.response?.statusMessage ?? '<none>'}');
      debugPrint('Server response body: ${e.response?.data ?? '<empty>'}');
      final requestId = e.response?.headers.value('x-request-id');
      if (requestId != null) debugPrint('Server request ID: $requestId');
      debugPrintStack(
        label: 'Client stack trace (not the server stack trace)',
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      gcSnack(context, mapDioError(e).message, error: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _chooseGovtId() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(context, ImageSource.camera)),
        ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(context, ImageSource.gallery)),
      ])),
    );
    if (source == null) return;
    try {
      final image = await _imagePicker.pickImage(
          source: source, imageQuality: 85, maxWidth: 1600, maxHeight: 1600);
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      if (bytes.isEmpty) {
        setState(() => _govtIdError = 'Selected document is empty');
        return;
      }
      setState(() {
        _govtIdFilename = image.name;
        _govtIdBytes = bytes;
        _govtIdError = null;
      });
    } on PlatformException catch (e) {
      if (mounted)
        gcSnack(context, e.message ?? 'Unable to select document', error: true);
    }
  }

  Future<void> _chooseProfilePicture() async {
    final source = await showModalBottomSheet<ImageSource>(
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
    if (source == null) return;

    try {
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (image == null || !mounted) return;
      final imageBytes = await image.readAsBytes();
      if (!mounted) return;
      if (imageBytes.isEmpty) {
        setState(() => _profilePictureError = 'Selected photo is empty');
        return;
      }
      final normalizedImage = normalizeKaragarProfilePicture(imageBytes);
      if (normalizedImage == null) {
        setState(() => _profilePictureError =
            'Could not compress this photo. Please choose another image.');
        return;
      }
      setState(() {
        _profilePictureFilename =
            imageBytes.length > maxKaragarProfilePictureBytes
                ? 'karagar-profile.jpg'
                : image.name;
        _profilePictureBytes = normalizedImage;
        _profilePictureError = null;
      });
    } on PlatformException catch (e) {
      if (mounted) {
        gcSnack(
          context,
          e.message ?? 'Unable to select the profile picture',
          error: true,
        );
      }
    }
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
            const GcSectionLabel('Profile Picture (required)'),
            _profilePictureField(),
            const GcSectionLabel('Profile Details'),
            _field(_nameCtrl, 'Full Name', icon: Icons.person_outline_rounded),
            _field(_phoneCtrl, 'Phone Number',
                required: false,
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone),
            _field(_specCtrl, 'Specialization',
                hint: 'e.g. Bangles & Chains', icon: Icons.diamond_outlined),
            const SizedBox(height: 6),
            const GcSectionLabel('Karagar Login'),
            _field(_usernameCtrl, 'Username',
                hint: 'e.g. ramesh01', icon: Icons.alternate_email_rounded),
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: TextFormField(
                controller: _passwordCtrl,
                obscureText: _obscurePassword,
                decoration: GcUi.input(
                  label: 'Password',
                  icon: Icons.lock_outline_rounded,
                  suffix: IconButton(
                    icon: Icon(_obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined),
                    color: GcUi.muted,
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
            ),
            const SizedBox(height: 20),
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

  Widget _profilePictureField() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: GcUi.card(radius: 18),
              child: Row(
                children: [
                  ClipOval(
                    child: _profilePictureBytes == null
                        ? Container(
                            width: 72,
                            height: 72,
                            color: GcUi.ivory,
                            child: const Icon(
                              Icons.person_outline_rounded,
                              color: GcUi.hint,
                              size: 36,
                            ),
                          )
                        : Image.memory(
                            _profilePictureBytes!,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting ? null : _chooseProfilePicture,
                      icon: Icon(_profilePictureBytes == null
                          ? Icons.add_a_photo_outlined
                          : Icons.edit_outlined),
                      label: Text(_profilePictureBytes == null
                          ? 'Choose photo'
                          : 'Change photo'),
                    ),
                  ),
                ],
              ),
            ),
            if (_profilePictureError != null)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 6),
                child: Text(
                  _profilePictureError!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _govtIdField() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: GcUi.card(radius: 18),
            child: _govtIdBytes == null
                ? Row(children: [
                    Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                            color: GcUi.ivory,
                            borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.badge_outlined,
                            color: GcUi.hint, size: 32)),
                    const SizedBox(width: 14),
                    Expanded(
                        child: OutlinedButton.icon(
                            onPressed: _isSubmitting ? null : _chooseGovtId,
                            icon: const Icon(Icons.upload_file_rounded),
                            label:
                                const Text('Upload Aadhaar / PAN / Voter ID'))),
                  ])
                : Row(children: [
                    ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(_govtIdBytes!,
                            width: 64, height: 64, fit: BoxFit.cover)),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Text(_govtIdFilename ?? 'Government ID selected',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, color: GcUi.ink))),
                    IconButton(
                        onPressed: _isSubmitting ? null : _chooseGovtId,
                        icon: const Icon(Icons.edit_outlined)),
                  ]),
          ),
          if (_govtIdError != null)
            Padding(
                padding: const EdgeInsets.only(left: 12, top: 6),
                child: Text(_govtIdError!,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12))),
        ]),
      );

  Widget _field(
    TextEditingController ctrl,
    String label, {
    String? hint,
    IconData? icon,
    bool required = true,
    TextInputType keyboardType = TextInputType.text,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: ctrl,
          keyboardType: keyboardType,
          decoration: GcUi.input(label: label, hint: hint, icon: icon),
          validator: required
              ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
              : null,
        ),
      );
}
