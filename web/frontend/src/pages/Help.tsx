import { useLanguage } from '../i18n/LanguageContext'

export default function Help() {
  const { t } = useLanguage()
  return (
    <div>
      <div className="page-header">
        <h1>{t('help.title')}</h1>
        <p>{t('help.subtitle')}</p>
      </div>
      <div className="panel help-content">
        <h2>{t('help.homeTitle')}</h2>
        <p>{t('help.homeBody')}</p>

        <h2>{t('help.recipesTitle')}</h2>
        <p>{t('help.recipesBody')}</p>

        <h2>{t('help.assistantTitle')}</h2>
        <p>{t('help.assistantBody')}</p>

        <h2>{t('help.plannerTitle')}</h2>
        <p>{t('help.plannerBody')}</p>

        <h2>{t('help.faqTitle')}</h2>
        <ul>
          <li><b>{t('help.faq1Title')}</b>：{t('help.faq1Body')}</li>
          <li><b>{t('help.faq2Title')}</b>：{t('help.faq2Body')}</li>
          <li><b>{t('help.faq3Title')}</b>：{t('help.faq3Body')}</li>
        </ul>
      </div>
    </div>
  )
}
