# Aggiunge al progetto Xcode l'estensione «Riquadro» (widget). La lancia la compilazione su GitHub prima dell'archivio.
require 'xcodeproj'
pr = Xcodeproj::Project.open('ios/Runner.xcodeproj')
exit if pr.targets.any? { |t| t.name == 'Riquadro' }
app = pr.targets.find { |t| t.name == 'Runner' }
gen = pr.files.find { |f| f.path&.end_with?('Generated.xcconfig') }
gruppo = pr.main_group.new_group('Riquadro', 'Riquadro')
comune = pr.main_group.new_group('Condiviso', 'Condiviso').new_file('NoteCondivise.swift')
est = pr.new_target(:app_extension, 'Riquadro', :ios, '17.0')
est.add_file_references([gruppo.new_file('Riquadro.swift'), comune])
app.add_file_references([comune])
est.build_configurations.each do |c|
  c.base_configuration_reference = gen
  c.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => 'it.pietrodefilippis.tknote.riquadro', 'PRODUCT_NAME' => 'Riquadro',
    'INFOPLIST_FILE' => 'Riquadro/Info.plist', 'CODE_SIGN_ENTITLEMENTS' => 'Riquadro/Riquadro.entitlements',
    'CODE_SIGN_STYLE' => 'Automatic', 'SWIFT_VERSION' => '5.0', 'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
    'TARGETED_DEVICE_FAMILY' => '1,2', 'SKIP_INSTALL' => 'YES', 'APPLICATION_EXTENSION_API_ONLY' => 'YES',
    'GENERATE_INFOPLIST_FILE' => 'NO',
    'LD_RUNPATH_SEARCH_PATHS' => ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks'])
end
app.build_configurations.each { |c| c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements' }
app.add_dependency(est)
fase = app.new_copy_files_build_phase('Estensioni')
fase.symbol_dst_subfolder_spec = :plug_ins
fase.add_file_reference(est.product_reference).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
# prima di «Thin Binary», altrimenti Xcode trova un giro chiuso fra le fasi
sottile = app.build_phases.index { |f| f.display_name == 'Thin Binary' }
app.build_phases.move(fase, sottile) if sottile
pr.save
