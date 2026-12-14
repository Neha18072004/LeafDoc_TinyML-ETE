// First launch: 3 intro slides, then the farmer profile ("sign up").
// The profile is stored only on this phone — there is no server.

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  static const _slides = [
    (
      icon: Icons.local_florist,
      title: 'Welcome to LeafDoc',
      text:
          'A plant doctor in your pocket. Photograph a leaf and find out in seconds whether it is '
          'healthy or diseased — and what to do about it.',
    ),
    (
      icon: Icons.memory,
      title: 'AI on a tiny chip',
      text:
          'The diagnosis is made by a small ESP32 microcontroller, not the cloud. Your phone takes the '
          'photo; the chip runs the neural network. No internet needed.',
    ),
    (
      icon: Icons.wifi_tethering,
      title: 'Getting ready',
      text:
          '1. Power the ESP32 (a power bank works).\n2. Join the WiFi “LeafDoc” — password leafdoc123.\n'
          '3. Open the Scan tab and take a photo of one leaf.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final last = _slides.length; // the profile form is the page after the slides
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final s in _slides) _Slide(icon: s.icon, title: s.title, text: s.text),
                  ListView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                    children: [
                      const Heading('Tell us about your farm', size: 26),
                      const SizedBox(height: 6),
                      Text(
                        'Saved only on this phone. Used to personalise LeafDoc and the assistant.',
                        style: TextStyle(color: LeafColors.textSecondary),
                      ),
                      const SizedBox(height: 20),
                      ProfileForm(
                        askPin: true,
                        submitLabel: 'Start using LeafDoc',
                        onSubmit: (p) => AppScope.of(context).saveProfile(p),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_page < last)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Row(
                  children: [
                    for (var i = 0; i <= last; i++)
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        width: i == _page ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _page ? LeafColors.accent : LeafColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => _pages.animateToPage(
                        last,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      ),
                      child: const Text('Skip'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () =>
                          _pages.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                      child: const Text('Next'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Slide extends StatelessWidget {
  const _Slide({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(color: LeafColors.accentLight, shape: BoxShape.circle),
          child: Icon(icon, size: 72, color: LeafColors.accent),
        ),
        const SizedBox(height: 32),
        Heading(title, size: 28),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, height: 1.5, color: LeafColors.textSecondary),
        ),
      ],
    ),
  );
}

/// The profile form, used for sign-up and on the Settings page.
class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key, this.initial, required this.onSubmit, required this.submitLabel, this.askPin = false});
  final FarmerProfile? initial;
  final ValueChanged<FarmerProfile> onSubmit;
  final String submitLabel;
  final bool askPin;

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _region = TextEditingController(text: widget.initial?.region ?? '');
  final _pin = TextEditingController();
  late final Set<String> _crops = {...?widget.initial?.crops};
  late String _farmSize = widget.initial?.farmSize ?? kFarmSizes.first;
  late String _language = widget.initial?.language ?? 'English';
  bool _usePin = false;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Your name', prefixIcon: Icon(Icons.person_outline)),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Please enter your name' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _region,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Village / district (optional)',
              prefixIcon: Icon(Icons.place_outlined),
            ),
          ),
          const SizedBox(height: 20),
          const Text('What do you grow?', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            'LeafDoc can check tomato, potato and bell pepper leaves.',
            style: TextStyle(fontSize: 12, color: LeafColors.textMuted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final c in kCropOptions)
                FilterChip(
                  label: Text(c),
                  selected: _crops.contains(c),
                  avatar: kSupportedCrops.contains(c) ? const Icon(Icons.eco, size: 16) : null,
                  onSelected: (on) => setState(() => on ? _crops.add(c) : _crops.remove(c)),
                ),
            ],
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: _farmSize,
            decoration: const InputDecoration(labelText: 'Farm size', prefixIcon: Icon(Icons.landscape_outlined)),
            items: [for (final f in kFarmSizes) DropdownMenuItem(value: f, child: Text(f))],
            onChanged: (v) => setState(() => _farmSize = v!),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _language,
            decoration: const InputDecoration(
              labelText: 'Assistant language',
              prefixIcon: Icon(Icons.translate),
              helperText: 'The Ask tab replies in this language',
            ),
            items: [for (final l in kLanguages) DropdownMenuItem(value: l, child: Text(l))],
            onChanged: (v) => setState(() => _language = v!),
          ),
          if (widget.askPin) ...[
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _usePin,
              onChanged: (v) => setState(() => _usePin = v),
              title: const Text('Protect with a PIN'),
              subtitle: const Text('Asked every time LeafDoc opens'),
            ),
            if (_usePin)
              TextFormField(
                controller: _pin,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: const InputDecoration(labelText: '4-digit PIN', prefixIcon: Icon(Icons.lock_outline)),
                validator: (v) => _usePin && !RegExp(r'^\d{4}$').hasMatch(v ?? '') ? 'Enter exactly 4 digits' : null,
              ),
          ],
          const SizedBox(height: 20),
          BigButton(
            icon: Icons.check,
            label: widget.submitLabel,
            onPressed: () {
              if (!_form.currentState!.validate()) return;
              widget.onSubmit(
                FarmerProfile(
                  name: _name.text.trim(),
                  region: _region.text.trim(),
                  crops: [
                    for (final c in kCropOptions)
                      if (_crops.contains(c)) c,
                  ],
                  farmSize: _farmSize,
                  language: _language,
                  pin: widget.askPin ? (_usePin ? _pin.text : null) : widget.initial?.pin,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
