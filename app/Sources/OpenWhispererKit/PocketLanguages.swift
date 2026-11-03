import Foundation

/// Pocket TTS in six more languages: Spanish, Italian, Portuguese, Dutch, German and French, each on
/// its own full model (the 100M architecture, int8, one run per sentence, as English), all in jane's
/// voice — the only voice whose states Kyutai publishes for them.
///
/// Owner, 3 Nov 2026: Pocket TTS is the only engine; Kokoro and Supertonic-3 are gone and nothing
/// replaces them, so these six are the languages besides English that have a voice at all. Taken
/// from Estia (local-assistant `tools/voice/Sources/VoiceCore/PocketLanguages.swift` at 71019c6d,
/// where the owner chose jane for these languages on 25 Oct): the revisions, the sha256 of every
/// file, jane's gain in each language and the six configs as the release program 3.3.0 embeds them.
/// Re-verified here on 3 Nov 2026 against the repository's own records (each weights file and jane
/// state by Hugging Face's sha256 header, each tokenizer downloaded and hashed); the tokenizers'
/// byte sizes come from that download.
///
/// Each language's files (about 227 MB) are fetched only when a line is first asked in it, or when
/// its voice is chosen; until they are checked, lines in it are not spoken.
extension PocketTTS {
    /// The voice the six languages are spoken in: only jane's states are published for them.
    public static let languageVoiceName = "jane"

    /// The revision of the six models' weights the release program names ("the retrained languages",
    /// 1 Oct); jane's states were recomputed with them in that upload and are pinned there too.
    static let languagesRevision = "1e08e6a23401048648a9fdcfde2f89348215c2a7"
    /// The tokenizers' revision the program names (French's own below).
    static let tokenizersRevision = "4e1e0a3e611c51c0b4ed8174fc10f32a54644303"

    /// The six, in Estia's order.
    public static let languageModels: [PocketModel] = [spanish, italian, portuguese, dutch, german, french]

    /// jane in each of the six, in `languageModels`' order.
    public static let languageVoices: [PocketVoice] = [
        languageJane(spanish, sha256: "a1f1c36c155e84da0bce58d635128059413e618324d47f9679aa012d8bdeb9a0", gainDB: -1.0),
        languageJane(italian, sha256: "b9787a3a8e3d3e608c493bd24ec2880fe65717807f938a8c1565c126590acdc4", gainDB: -3.5),
        languageJane(portuguese, sha256: "161d4cc6b023d20207220d3687e42d41847c1f823956062646b0c9e22705805e", gainDB: -1.0),
        languageJane(dutch, sha256: "36816d4767fe69a67eeb4d9778c71eea272f34d99d63c2af8c47cf772339b5c1", gainDB: -4.5),
        languageJane(german, sha256: "bd1bc91fd38a724b14f5c9cb4d67327f968568beb28d72fe7bb81f0fba75b685", gainDB: -4.5),
        languageJane(french, sha256: "1482685d8a1a22a7294df650f61293bab353445710e26a60ae057cbf4ad85221", gainDB: -3.5),
    ]

    /// jane on one language's model: VCTK p339's voice state as Kyutai published it for that model
    /// (7,325,496 bytes each), at the gain Estia measured against af_heart's level. No persona key:
    /// the hook's `pocket:*` arm gives these voices none, they get the reply-language line instead.
    static func languageJane(_ model: PocketModel, sha256: String, gainDB: Double) -> PocketVoice {
        PocketVoice(
            name: languageVoiceName, displayName: "Jane", gender: "Female", region: "", personaKey: nil, gainDB: gainDB,
            file: PocketFile(name: "\(model.name)/voices/jane.safetensors",
                             url: hubURL(languagesRevision, "languages/\(model.name)/embeddings/jane.safetensors"),
                             sha256: sha256, bytes: 7_325_496),
            bundled: false, model: model)
    }

    /// One language's full model: its weights (219,029,196 bytes, as English's), its tokenizer.json,
    /// each in a folder of the language's name inside Pocket's folder.
    static func languageModel(
        _ name: String, _ language: String, weights: String, tokenizer: String, tokenizerBytes: Int,
        tokenizerAt: String = tokenizersRevision, head: String
    ) -> PocketModel {
        PocketModel(
            name: name, language: language,
            weights: PocketFile(name: "\(name)/model.safetensors",
                                url: hubURL(languagesRevision, "languages/\(name)/model.safetensors"),
                                sha256: weights, bytes: 219_029_196),
            tokenizer: PocketFile(name: "\(name)/tokenizer.json",
                                  url: hubURL(tokenizerAt, "languages/\(name)/tokenizer.json"),
                                  sha256: tokenizer, bytes: tokenizerBytes),
            config: "weights_path: {weights}\n\n" + head + "\n\n" + languageBody)
    }

    static let spanish = languageModel(
        "spanish", "es", weights: "c4988ff376692f2ab1e85b17350755b08f16e49c0b5f0de8b271efa9abd71de7",
        tokenizer: "9ade09bbdc64ab2b59952b90773fa0890b780ece4fd5aef0d36a00c6ad5f0531", tokenizerBytes: 246_610,
        head: spanishHead)
    static let italian = languageModel(
        "italian", "it", weights: "16365c43eaabee9b222cd414d6a48f0976b4800a21fe5d55253f645eff7eeb1f",
        tokenizer: "4bc1c0d4d54f9480183e94c94cfabf74fd89b0912537d4ef607d1982c4a381ec", tokenizerBytes: 246_586,
        head: italianHead)
    static let portuguese = languageModel(
        "portuguese", "pt", weights: "28e20f32515ba8bd0eaec69671f11f8921414fcdc375aa072fa09f46cc1057c5",
        tokenizer: "b33e269f7f042a763080d71ba087d74d2f6759674b238a723c028e436b1a25ab", tokenizerBytes: 247_014,
        head: portugueseHead)
    static let dutch = languageModel(
        "dutch", "nl", weights: "59b5c3249ab05e8b5fcb0a296e9b0cb0c0a20da5e1fd28c04bb90b2175612aeb",
        tokenizer: "e6f610b98c427641b4ab0e1024dca7843e3d6b620871a14b204932e42c5a1736", tokenizerBytes: 245_206,
        head: dutchHead)
    static let german = languageModel(
        "german", "de", weights: "9fe42605604832349e3f495177bde56b77ae8fee73b2ed4b63236092ccde7621",
        tokenizer: "2d77849811e3d1b6ae80e5b11b203f57e1847901104d8a0573b34f46f8dddb53", tokenizerBytes: 245_966,
        head: germanHead)
    static let french = languageModel(
        "french", "fr", weights: "56366cfed6c25bfcd3bf4c61e66e06efaf52e78a5d06e1dcade1c588495bc699",
        tokenizer: "6211acffe9cb95172f71f0051f18e26ea305b2b32ea00b331ee976551c70887f", tokenizerBytes: 246_403,
        tokenizerAt: "8843db76457a91db32077edf8dfcd1c0e3e755fd", head: frenchHead)
}

// MARK: - The six configs, as the release program 3.3.0 embeds them (`spanish` ... `french`): each its own
// head (the characters absent from its training data; French and German without semicolons), then one body.
// Copied from Estia byte for byte.

private let spanishHead = """
    replace_characters:
      '"': ''
      '“': ''
      '”': ''
      '„': ''
      '«': ''
      '»': ''
      '’': ''''
      '‘': ''''
      '(': ''
      ')': ''
      '[': ''
      ']': ''
      '¡': ''
      '¿': ''
      '–': ','
    """

private let italianHead = """
    replace_characters:
      '"': ''
      '“': ''
      '”': ''
      '„': ''
      '«': ''
      '»': ''
      '’': ''''
      '‘': ''''
      '(': ''
      ')': ''
      '[': ''
      ']': ''
      '–': ','
    """

private let portugueseHead = """
    replace_characters:
      '"': ''
      '“': ''
      '”': ''
      '„': ''
      '«': ''
      '»': ''
      '’': ''''
      '‘': ''''
      '(': ''
      ')': ''
      '[': ''
      ']': ''
      '–': ','
    """

private let dutchHead = """
    replace_characters:
      '"': ''
      '“': ''
      '”': ''
      '„': ''
      '«': ''
      '»': ''
      '’': ''''
      '‘': ''''
      '(': ''
      ')': ''
      '[': ''
      ']': ''
      '–': ','
    """

private let germanHead = """
    remove_semicolons: true
    replace_characters:
      '"': ''
      '“': ''
      '”': ''
      '„': ''
      '«': ''
      '»': ''
      '’': ''''
      '‘': ''''
      '(': ''
      ')': ''
      '[': ''
      ']': ''
      '–': ','
      '—': ','
    """

private let frenchHead = """
    remove_semicolons: true
    # Replace characters that are absent from the training data.
    replace_characters:
      '"': ''
      '“': ''
      '”': ''
      '„': ''
      '«': ''
      '»': ''
      '’': "'"
      '‘': "'"
      ':': ','
      '(': ''
      ')': ''
      '[': ''
      ']': ''
      '–': ','
    """

private let languageBody = """
    flow_lm:
      insert_bos_before_voice: true
      dtype: float32
      flow:
        depth: 6
        dim: 512
      transformer:
        d_model: 1024
        hidden_scale: 4
        max_period: 10000
        num_heads: 16
        num_layers: 6
      lookup_table:
        dim: 1024
        n_bins: 4000
        tokenizer: tokenizers
        tokenizer_path: {tokenizer}
      #weights_path: partial.safetensors

    mimi:
      dtype: float32
      sample_rate: 24000
      inner_dim: 32
      outer_dim: 512
      channels: 1
      frame_rate: 12.5
      seanet:
        dimension: 512
        channels: 1
        n_filters: 64
        n_residual_layers: 1
        ratios:
        - 6
        - 5
        - 4
        kernel_size: 7
        residual_kernel_size: 3
        last_kernel_size: 3
        dilation_base: 2
        pad_mode: constant
        compress: 2
      transformer:
        d_model: 512
        num_heads: 8
        num_layers: 2
        layer_scale: 0.01
        context: 250
        dim_feedforward: 2048
        input_dimension: 512
        output_dimensions:
        - 512
      quantizer:
        dimension: 32
        output_dimension: 512
      #weights_path: codec.safetensors

    """
