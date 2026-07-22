class_name LocalizationService
extends RefCounted

const SUPPORTED_LOCALES := ["zh_CN", "en", "sv"]


func set_locale(locale: String) -> void:
	if locale in SUPPORTED_LOCALES:
		TranslationServer.set_locale(locale)

