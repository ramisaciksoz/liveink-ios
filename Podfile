# SORU123 (Hat U-MK): Google ML Kit — internetsiz el yazısı okuma (cihazda). Google ML Kit'i iPhone'a YALNIZ CocoaPods ile veriyor.
# Sıra (Actions'ta araclar/pod-kur.sh): xcodegen generate → pod install → Liveink.xcworkspace ile derle.
# CocoaPods trunk 2 Ara 2026'dan beri salt okunur: yeni sürüm gelmez, buradaki sürümler (Haziran 2025) kurulmaya devam eder.
platform :ios, '16.4'
project 'Liveink.xcodeproj'
workspace 'Liveink.xcworkspace'
install! 'cocoapods', :warn_for_unused_master_specs_repo => false

target 'Liveink' do
  use_frameworks! :linkage => :static
  pod 'GoogleMLKit/DigitalInkRecognition', '9.0.0'  # → MLKitDigitalInkRecognition 8.0.0, MLKitCommon 14.0.0, MLKitMDD 10.0.0

  target 'LiveinkTestleri' do
    inherit! :search_paths
  end
end

# Pod hedefleri uygulamanın en düşük iOS'unda derlensin (eski hedef uyarıları olmasın).
post_install do |kurucu|
  kurucu.pods_project.targets.each do |hedef|
    hedef.build_configurations.each do |ayar|
      ayar.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '16.4'
    end
  end
end

# ML Kit'in hazır (ikili) çerçevelerinde arm64 SİMÜLATÖR dilimi yok (yalnız x86_64 simülatör + arm64 cihaz) ve podspec'leri
# EXCLUDED_ARCHS[sdk=iphonesimulator*] = arm64 koyuyor → Apple çipli Mac'te (Actions dahil) simülatör derlemesi bozulur.
# Çözüm: o ayar silinir; ML Kit çerçeveleri ayrı bir değişkenden (LIVEINK_MLKIT_LDFLAGS) bağlanır, o da simülatörde BOŞ.
# (Koşullu OTHER_LDFLAGS[sdk=…] = $(inherited) … olmaz: $(inherited) aynı düzeydeki koşulsuz değeri de getirir.)
# Swift: ElYazisi.swift'te #if !targetEnvironment(simulator); simülatörde köprü { var: false }. Cihaz derlemesi ML Kit'i tam bağlar.
post_integrate do |kurucu|
  mlkit = %w[MLKitCommon MLKitDigitalInkRecognition MLKitMDD]
  Dir.glob(File.join(kurucu.sandbox.root.to_s, 'Target Support Files', '**', '*.xcconfig')).each do |yol|
    eski = File.read(yol)
    yeni = eski.lines.reject { |s| s.start_with?('EXCLUDED_ARCHS[sdk=iphonesimulator*]') }.join
    yeni = yeni.sub(/^OTHER_LDFLAGS = (.*)$/) do
      tum = Regexp.last_match(1)
      var = mlkit.select { |c| tum.include?(%( -framework "#{c}")) }
      next "OTHER_LDFLAGS = #{tum}" if var.empty?
      temiz = var.reduce(tum) { |s, c| s.gsub(%( -framework "#{c}"), '') }
      ["OTHER_LDFLAGS = #{temiz} $(LIVEINK_MLKIT_LDFLAGS)",
       "LIVEINK_MLKIT_LDFLAGS = #{var.map { |c| %(-framework "#{c}") }.join(' ')}",
       'LIVEINK_MLKIT_LDFLAGS[sdk=iphonesimulator*] ='].join("\n")
    end
    File.write(yol, yeni) if yeni != eski
  end
end
