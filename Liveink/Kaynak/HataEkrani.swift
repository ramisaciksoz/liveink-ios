import UIKit

final class HataEkrani: UIView {  // ana sayfa hiç yüklenemezse "Bağlantı bekleniyor" (web'deki ekranla aynı görünüş)
    private let yenidenDene: () -> Void
    private let dugme: UIButton
    private(set) var denemede = false

    init(yenidenDene: @escaping () -> Void) {
        self.yenidenDene = yenidenDene
        var ayar = UIButton.Configuration.filled()
        ayar.baseBackgroundColor = BaglantiRenkleri.dugme
        ayar.baseForegroundColor = .white
        ayar.cornerStyle = .medium
        ayar.contentInsets = NSDirectionalEdgeInsets(top: 13, leading: 16, bottom: 13, trailing: 16)
        ayar.imagePadding = 8
        dugme = UIButton(configuration: ayar)
        super.init(frame: .zero)
        backgroundColor = BaglantiRenkleri.zemin
        accessibilityIdentifier = "hataEkrani"

        let kart = UIView()
        kart.backgroundColor = BaglantiRenkleri.kart
        kart.layer.cornerRadius = 18
        kart.layer.cornerCurve = .continuous
        kart.layer.shadowColor = UIColor.black.cgColor
        kart.layer.shadowOpacity = 0.08
        kart.layer.shadowRadius = 18
        kart.layer.shadowOffset = CGSize(width: 0, height: 6)
        kart.translatesAutoresizingMaskIntoConstraints = false
        addSubview(kart)

        let logo = HataEkrani.logo()
        let simge = HataEkrani.simge()

        let baslik = UILabel()
        baslik.text = BaglantiMetni.baslik
        baslik.font = UIFontMetrics(forTextStyle: .title3).scaledFont(for: UIFont.systemFont(ofSize: 20, weight: .bold), maximumPointSize: 30)
        baslik.adjustsFontForContentSizeCategory = true
        baslik.textColor = BaglantiRenkleri.baslik
        baslik.textAlignment = .center
        baslik.numberOfLines = 0
        baslik.accessibilityTraits = .header

        let aciklama = UILabel()
        aciklama.text = BaglantiMetni.aciklama
        aciklama.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont.systemFont(ofSize: 15), maximumPointSize: 24)
        aciklama.adjustsFontForContentSizeCategory = true
        aciklama.textColor = BaglantiRenkleri.yazi
        aciklama.textAlignment = .center
        aciklama.numberOfLines = 0

        dugme.accessibilityIdentifier = "yenidenDene"
        dugme.addAction(UIAction { [weak self] _ in self?.yenidenDene() }, for: .primaryActionTriggered)

        let yigin = UIStackView(arrangedSubviews: [logo, simge, baslik, aciklama, dugme])
        yigin.axis = .vertical
        yigin.alignment = .center
        yigin.spacing = 8
        yigin.setCustomSpacing(20, after: logo)
        yigin.setCustomSpacing(16, after: simge)
        yigin.setCustomSpacing(22, after: aciklama)
        yigin.translatesAutoresizingMaskIntoConstraints = false
        kart.addSubview(yigin)

        let genislik = kart.widthAnchor.constraint(equalTo: safeAreaLayoutGuide.widthAnchor, constant: -48)
        genislik.priority = .defaultHigh
        let ortala = kart.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor)
        ortala.priority = .defaultHigh
        NSLayoutConstraint.activate([
            kart.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
            ortala,
            genislik,
            kart.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
            kart.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 24),
            kart.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: 16),
            kart.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor, constant: -16),
            yigin.topAnchor.constraint(equalTo: kart.topAnchor, constant: 28),
            yigin.bottomAnchor.constraint(equalTo: kart.bottomAnchor, constant: -24),
            yigin.leadingAnchor.constraint(equalTo: kart.leadingAnchor, constant: 24),
            yigin.trailingAnchor.constraint(equalTo: kart.trailingAnchor, constant: -24),
            baslik.widthAnchor.constraint(equalTo: yigin.widthAnchor),
            aciklama.widthAnchor.constraint(equalTo: yigin.widthAnchor),
            dugme.widthAnchor.constraint(equalTo: yigin.widthAnchor),
        ])
        deneniyor(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmaz") }

    func deneniyor(_ evet: Bool) {  // düğme: "Yeniden dene" ↔ "Yeniden deneniyor…"
        denemede = evet
        var ayar = dugme.configuration ?? UIButton.Configuration.filled()
        var yazi = AttributedString(evet ? BaglantiMetni.deneniyor : BaglantiMetni.dugme)
        yazi.font = UIFontMetrics(forTextStyle: .headline).scaledFont(for: UIFont.systemFont(ofSize: 16, weight: .semibold), maximumPointSize: 22)
        ayar.attributedTitle = yazi
        ayar.showsActivityIndicator = evet
        dugme.configuration = ayar
    }

    private static func logo() -> UIView {  // uygulama simgesi + "Live" "ink"
        let resim = UIImageView(image: UIImage(named: "LogoSimge"))
        resim.contentMode = .scaleAspectFit
        resim.layer.cornerRadius = 8
        resim.layer.cornerCurve = .continuous
        resim.clipsToBounds = true
        resim.translatesAutoresizingMaskIntoConstraints = false

        let yaziTipi = UIFont.systemFont(ofSize: 21, weight: .bold)
        let ad = NSMutableAttributedString(string: "Live", attributes: [.font: yaziTipi, .foregroundColor: BaglantiRenkleri.baslik])
        ad.append(NSAttributedString(string: "ink", attributes: [.font: yaziTipi, .foregroundColor: Ayarlar.kirmizi]))
        let etiket = UILabel()
        etiket.attributedText = ad

        let satir = UIStackView(arrangedSubviews: [resim, etiket])
        satir.axis = .horizontal
        satir.alignment = .center
        satir.spacing = 8
        satir.isAccessibilityElement = true
        satir.accessibilityLabel = "Liveink"
        NSLayoutConstraint.activate([
            resim.widthAnchor.constraint(equalToConstant: 36),
            resim.heightAnchor.constraint(equalToConstant: 36),
        ])
        return satir
    }

    private static func simge() -> UIView {  // açık mor daire içinde kesik Wi-Fi
        let daire = UIView()
        daire.backgroundColor = BaglantiRenkleri.simgeZemini
        daire.layer.cornerRadius = 28
        daire.translatesAutoresizingMaskIntoConstraints = false
        let resim = UIImageView(image: UIImage(systemName: "wifi.slash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)))
        resim.tintColor = BaglantiRenkleri.dugme
        resim.translatesAutoresizingMaskIntoConstraints = false
        daire.addSubview(resim)
        NSLayoutConstraint.activate([
            daire.widthAnchor.constraint(equalToConstant: 56),
            daire.heightAnchor.constraint(equalToConstant: 56),
            resim.centerXAnchor.constraint(equalTo: daire.centerXAnchor),
            resim.centerYAnchor.constraint(equalTo: daire.centerYAnchor),
        ])
        return daire
    }
}

final class YukleniyorEkrani: UIView {
    init() {
        super.init(frame: .zero)
        backgroundColor = Ayarlar.lacivert
        isUserInteractionEnabled = false
        let resim = UIImageView(image: UIImage(named: "LaunchLogo"))
        resim.contentMode = .scaleAspectFit
        resim.translatesAutoresizingMaskIntoConstraints = false
        let donen = UIActivityIndicatorView(style: .medium)
        donen.color = UIColor.white.withAlphaComponent(0.7)
        donen.startAnimating()
        donen.translatesAutoresizingMaskIntoConstraints = false
        addSubview(resim)
        addSubview(donen)
        NSLayoutConstraint.activate([
            resim.centerXAnchor.constraint(equalTo: centerXAnchor),
            resim.centerYAnchor.constraint(equalTo: centerYAnchor),
            resim.widthAnchor.constraint(equalToConstant: 120),
            resim.heightAnchor.constraint(equalToConstant: 120),
            donen.centerXAnchor.constraint(equalTo: centerXAnchor),
            donen.topAnchor.constraint(equalTo: resim.bottomAnchor, constant: 28),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmaz") }
}
