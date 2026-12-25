import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:emergency108_app/core/theme/app_theme.dart';
import 'package:emergency108_app/features/profile/data/profile_repository.dart';
import 'package:emergency108_app/features/location/presentation/screens/location_permission_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _allergiesController = TextEditingController();
  final TextEditingController _conditionsController = TextEditingController();
  String _selectedGender = 'Male';
  String _emergencyContact = '';
  DateTime? _selectedDOB;
  String _selectedBloodGroup = 'Select';
  bool _isLoading = false;
  
  final List<String> _bloodGroups = [
    'Select',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  bool _isEditing = true;
  bool _isProfileComplete = false;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    final profile = await ref.read(profileRepositoryProvider).getUserProfile();
    final name = profile['name'] ?? '';
    if (!mounted) return;
    if (name.isNotEmpty) {
      setState(() {
        _nameController.text = name;
        _addressController.text = profile['address'] ?? '';
        _allergiesController.text = profile['allergies'] ?? '';
        _conditionsController.text = profile['conditions'] ?? '';
        _emergencyContact = profile['emergencyContact'] ?? '';
        _selectedGender = profile['gender'] ?? 'Male';
        final dobStr = profile['dob'];
        if (dobStr != null && dobStr.isNotEmpty) {
          try {
            _selectedDOB = DateFormat('yyyy-MM-dd').parse(dobStr);
          } catch(e) {}
        }
        _selectedBloodGroup = profile['bloodGroup'] ?? 'Select';
        _isProfileComplete = true;
        _isEditing = false;
      });
    } else {
      setState(() {
        _allergiesController.text = profile['allergies'] ?? '';
        _conditionsController.text = profile['conditions'] ?? '';
        _emergencyContact = profile['emergencyContact'] ?? '';
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _allergiesController.dispose();
    _conditionsController.dispose();
    super.dispose();
  }

  Future<void> _selectEmergencyContact() async {
    try {
      if (!await FlutterContacts.requestPermission()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Allow contacts access to choose a contact.')),
        );
        return;
      }
      final contacts = await FlutterContacts.getContacts(withProperties: true);
      if (!mounted) return;
      final selected = await showModalBottomSheet<Contact>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: ListView.builder(
            itemCount: contacts.length,
            itemBuilder: (context, index) {
              final contact = contacts[index];
              final number = contact.phones.isEmpty
                  ? 'No phone number'
                  : contact.phones.first.number;
              return ListTile(
                title: Text(contact.displayName),
                subtitle: Text(number),
                onTap: () => Navigator.pop(context, contact),
              );
            },
          ),
        ),
      );
      if (selected == null || !mounted) return;
      if (selected.phones.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That contact has no phone number.')),
        );
        return;
      }
      setState(() {
        _emergencyContact =
            '${selected.displayName} · ${selected.phones.first.number}';
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open contacts: $error')),
      );
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    if (!_isEditing) return;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().subtract(const Duration(days: 365 * 25)),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFFE60D11),
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black87,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDOB) {
      setState(() {
        _selectedDOB = picked;
      });
    }
  }

  void _saveDetails() async {
    // Validation
    if (_nameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name')),
      );
      return;
    }
    if (_addressController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your address')),
      );
      return;
    }
    if (_selectedDOB == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your date of birth')),
      );
      return;
    }
    
    setState(() => _isLoading = true);
    
    try {
      // Calculate age from DOB
      final now = DateTime.now();
      int age = now.year - _selectedDOB!.year;
      if (now.month < _selectedDOB!.month || 
          (now.month == _selectedDOB!.month && now.day < _selectedDOB!.day)) {
        age--;
      }
      
      // Format DOB as yyyy-MM-dd
      final dobString = DateFormat('yyyy-MM-dd').format(_selectedDOB!);
      
      // Call API
      await ref.read(profileRepositoryProvider).updateProfile(
        name: _nameController.text,
        address: _addressController.text,
        gender: _selectedGender,
        dateOfBirth: dobString,
        age: age,
        bloodGroup: _selectedBloodGroup != 'Select' ? _selectedBloodGroup : null,
        allergies: _allergiesController.text.trim(),
        conditions: _conditionsController.text.trim(),
        emergencyContact: _emergencyContact,
      );
      
      if (!mounted) return;
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile saved successfully!'),
          backgroundColor: Colors.green,
        ),
      );
      
      // Navigate to location permission screen
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => const LocationPermissionScreen(),
        ),
      );
      
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: AppTheme.backgroundGradient,
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  
                  // Top action bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Back button if needed, or empty space
                      if (GoRouter.of(context).canPop())
                        IconButton(
                           icon: const Icon(Icons.arrow_back, color: Colors.black87),
                           onPressed: () => context.pop(),
                        )
                      else
                        const SizedBox(width: 48),

                      if (_isProfileComplete)
                        IconButton(
                          icon: Icon(
                            _isEditing ? Icons.close : Icons.edit,
                            color: Colors.black87,
                          ),
                          onPressed: () {
                            setState(() {
                              _isEditing = !_isEditing;
                            });
                          },
                        )
                      else
                        const SizedBox(width: 48),
                    ],
                  ),
                  
                  // Title
                Text(
                  'Set Up Your Profile',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                
                const SizedBox(height: 8),
                
                // Subtitle
                Text(
                  'This helps doctors and emergency\nresponders identify you',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: Colors.black54,
                  ),
                ),
                
                const SizedBox(height: 40),
                
                // Full Name Label
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Full Name',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ),
                
                const SizedBox(height: 8),
                
                // Full Name Input
                TextField(
                  controller: _nameController,
                  enabled: _isEditing,
                  textInputAction: TextInputAction.next,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    color: _isEditing ? Colors.black87 : Colors.black54,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Colors.black.withOpacity(0.2),
                        width: 1,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Colors.black.withOpacity(0.2),
                        width: 1,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: Colors.black,
                        width: 1.5,
                      ),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Colors.black.withOpacity(0.1),
                        width: 1,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
                
                const SizedBox(height: 24),
                
                // Address Label
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Address',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ),
                
                const SizedBox(height: 8),
                
                // Address Input
                TextField(
                  controller: _addressController,
                  enabled: _isEditing,
                  textInputAction: TextInputAction.done,
                  maxLines: 2,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    color: _isEditing ? Colors.black87 : Colors.black54,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Colors.black.withOpacity(0.2),
                        width: 1,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Colors.black.withOpacity(0.2),
                        width: 1,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: Colors.black,
                        width: 1.5,
                      ),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Colors.black.withOpacity(0.1),
                        width: 1,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
                
                const SizedBox(height: 24),
                
                // Gender Label
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Gender',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ),
                
                const SizedBox(height: 12),
                
                // Gender Radio Buttons
                Row(
                  children: [
                    _buildGenderOption('Male'),
                    const SizedBox(width: 20),
                    _buildGenderOption('Female'),
                    const SizedBox(width: 20),
                    _buildGenderOption('Other'),
                  ],
                ),
                
                const SizedBox(height: 24),
                
                // Date of Birth Label
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Date of Birth',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ),
                
                const SizedBox(height: 8),
                
                // Date of Birth Selector
                GestureDetector(
                  onTap: () => _selectDate(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.black.withOpacity(0.2),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _selectedDOB == null
                              ? 'Select Date'
                              : DateFormat('dd/MM/yyyy').format(_selectedDOB!),
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            color: _selectedDOB == null
                                ? Colors.black38
                                : Colors.black87,
                          ),
                        ),
                        Icon(
                          Icons.calendar_today,
                          color: Colors.black.withOpacity(0.6),
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 24),
                
                // Blood Group Label
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Blood Group',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ),
                
                const SizedBox(height: 8),
                
                // Blood Group Dropdown
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.black.withOpacity(0.2),
                      width: 1,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedBloodGroup,
                      isExpanded: true,
                      icon: Icon(
                        Icons.arrow_drop_down,
                        color: Colors.black.withOpacity(0.6),
                      ),
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        color: Colors.black87,
                      ),
                      dropdownColor: Colors.white,
                      items: _bloodGroups.map((String value) {
                        return DropdownMenuItem<String>(
                          value: value,
                          child: Text(
                            value,
                            style: GoogleFonts.inter(
                              color: value == 'Select'
                                  ? Colors.black38
                                  : Colors.black87,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: _isEditing ? (String? newValue) {
                        setState(() {
                          _selectedBloodGroup = newValue!;
                        });
                      } : null,
                    ),
                  ),
                ),
                
                const SizedBox(height: 24),
                TextField(
                  controller: _allergiesController,
                  enabled: _isEditing,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Allergies',
                    hintText: 'List known allergies, if any',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _conditionsController,
                  enabled: _isEditing,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Medical conditions',
                    hintText: 'Conditions responders should know',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Emergency contact',
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _isEditing ? _selectEmergencyContact : null,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: Text(
                    _emergencyContact.isEmpty
                        ? 'Choose from contacts'
                        : _emergencyContact,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.ink,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    side: const BorderSide(color: AppTheme.line),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                
                // Save Details Button (only shown if editing)
                if (_isEditing)
                  SizedBox(
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _saveDetails,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.ink,
                        disabledBackgroundColor: const Color(0xFFD4D4D8),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Save Medical ID',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                    ),
                  ),
                
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildGenderOption(String gender) {
    final isSelected = _selectedGender == gender;
    return GestureDetector(
      onTap: _isEditing ? () {
        setState(() {
          _selectedGender = gender;
        });
      } : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.black87,
                width: 2,
              ),
              color: isSelected ? Colors.black87 : Colors.transparent,
            ),
            child: isSelected
                ? const Center(
                    child: Icon(
                      Icons.circle,
                      size: 10,
                      color: Colors.white,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 6),
          Text(
            gender,
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
