<%@ Page Language="VB" AutoEventWireup="false" MasterPageFile="~/Page.master" CodeFile="Default.aspx.vb" Inherits="_Default" %>
<asp:Content ID="cntTitle" ContentPlaceHolderID="TitleContent" runat="server">
    <asp:Literal ID="litHomePageTitle" runat="server" Mode="Encode" />
</asp:Content>

<asp:Content ID="cntDiscoveryHead" ContentPlaceHolderID="HeadContent" runat="server">
    <style id="ksShoppingDecisionStyles">
        #KsLocalAiSearch130 .ks-guide-fields textarea { width: 100%; min-width: 0; min-height: 80px; padding: 10px 12px; border: 1px solid #78838f; border-radius: 6px; background: #fff; color: #17212c; font: inherit; font-size: 16px; line-height: 1.5; resize: vertical; }
        #KsLocalAiSearch130 .ks-guide-fields textarea[aria-invalid="true"] { border-color: #a0231b; }
        #KsLocalAiSearch130 .ks-guide-brief-preview { padding: 12px; margin-top: 16px; border-left: 3px solid #64748b; background: #f8fafc; overflow-wrap: anywhere; }
        #KsLocalAiSearch130 .ks-guide-brief-preview p { margin: 0 0 6px; }
        #KsLocalAiSearch130 .ks-guide-evidence { padding-left: 18px; margin: 0; color: #334155; font-size: 14px; line-height: 1.5; overflow-wrap: anywhere; }
        #KsLocalAiSearch130 .ks-guide-unverified { color: #475569; font-size: 14px; line-height: 1.5; overflow-wrap: anywhere; }
        #KsLocalAiSearch130 .ks-guide-decision-summary { padding: 12px 16px; margin-bottom: 16px; border-left: 3px solid #64748b; background: #f8fafc; overflow-wrap: anywhere; }
        #KsLocalAiSearch130 .ks-guide-decision-summary p { margin: 0 0 8px; }
        #KsLocalAiSearch130 .ks-guide-difference td { background: #f8fafc; }
        #KsLocalAiSearch130 .ks-guide-match { font-weight: 600; color: #24313f; }
        #KsLocalAiSearch130 .ks-guide-product-cta { padding: 10px 12px; text-align: center; overflow-wrap: anywhere; }
        #KsLocalAiSearch130 [data-ks-advisor-panel] { margin-top: 16px; }
        #KsLocalAiSearch130 [data-ks-advisor-panel] select { display: block; width: 100%; min-width: 0; min-height: 44px; border: 1px solid #78838f; border-radius: 6px; background: #fff; color: #24313f; padding: 8px; font: inherit; }
        #KsLocalAiSearch130 [data-ks-advisor-panel] summary { cursor: pointer; }
        #KsLocalAiSearch130 .ks-advisor-facts { overflow-wrap: anywhere; font-size: 14px; line-height: 1.5; }
        #KsLocalAiSearch130 .ks-advisor-facts dt { font-weight: 600; margin-top: 8px; }
        #KsLocalAiSearch130 .ks-advisor-facts dd { margin: 0 0 8px; }

        /* Page-scoped guide presentation; shared header and theme assets stay independent. */
        #KsLocalAiSearch130 { padding: 12px 0; margin: 0; scroll-margin-top: 24px; }
        #KsLocalAiSearch130 .ks-ai130-shell { display: block; padding: 18px; border: 1px solid #dce2e8; border-top: 3px solid var(--primary-2, #b32119); border-radius: 14px; background: #fff; box-shadow: 0 6px 24px rgba(24,39,56,.06); }
        #KsLocalAiSearch130 h2 { font-size: clamp(24px, 2.2vw, 30px); line-height: 1.2; margin: 0 0 6px; letter-spacing: -.02em; color: var(--main, #24313f); }
        #KsLocalAiSearch130 #ksGuideIntro { display: block; margin: 0 0 10px; color: #475569; font-size: 14px; line-height: 18px; font-weight: 400; }
        #KsLocalAiSearch130 [data-ks-guide-fields] { margin: 0; }
        #KsLocalAiSearch130 .ks-guide-entry-row { display: grid; grid-template-columns: minmax(0,1fr) auto; gap: 8px; align-items: start; }
        #KsLocalAiSearch130 .ks-guide-entry-row input { height: 48px; border-color: #a4afbc; border-radius: 8px; padding: 10px; }
        #KsLocalAiSearch130 .ks-guide-entry-row .ks-guide-primary { min-height: 48px; padding: 10px 14px; font-size: 14px; border-radius: 8px; max-width: 190px; }
        #KsLocalAiSearch130 .ks-guide-toolbar { display: flex; flex-wrap: wrap; gap: 6px 12px; align-items: start; margin-top: 6px; }
        #KsLocalAiSearch130 .ks-guide-path, #KsLocalAiSearch130 .ks-guide-advanced > summary { display: flex; align-items: center; min-height: 44px; padding: 8px 0; background: transparent; border: 0; color: var(--main, #24313f); font: inherit; font-size: 14px; font-weight: 600; text-align: left; cursor: pointer; }
        #KsLocalAiSearch130 .ks-guide-path[aria-pressed="true"] { color: var(--primary-2, #b32119); text-decoration: underline; text-underline-offset: 4px; }
        #KsLocalAiSearch130 .ks-guide-advanced { min-width: 0; }
        #KsLocalAiSearch130 .ks-guide-advanced > summary { display: list-item; max-width: 150px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
        #KsLocalAiSearch130 .ks-guide-advanced[open] { flex-basis: 100%; }
        #KsLocalAiSearch130 .ks-guide-advanced[open] > summary { max-width: none; }
        #KsLocalAiSearch130 .ks-guide-advanced-body { padding: 12px 0 4px; border-top: 1px solid #e2e8f0; }
        #KsLocalAiSearch130 .ks-guide-next { margin-top: 12px; border: 0; background: transparent; padding: 0; }
        #KsLocalAiSearch130[data-ks-guide-bound] [data-ks-guide-idle] { display: none; }
        #KsLocalAiSearch130 .ks-guide-mode-review { padding: 12px; border-left: 3px solid var(--primary-2, #b32119); background: #f8fafc; }
        #KsLocalAiSearch130 .ks-guide-mode-review button { margin: 6px 8px 0 0; }
        #KsLocalAiSearch130 .ks-guide-criteria-summary { margin-top: 8px; padding: 10px; border: 1px solid #d4dce5; border-radius: 8px; background: #f8fafc; }
        #KsLocalAiSearch130 .ks-guide-criteria-summary h3 { margin: 0 0 6px; font-size: 14px; line-height: 20px; font-weight: 600; }
        #KsLocalAiSearch130 [data-ks-advisor-criteria] { display: flex; flex-wrap: wrap; gap: 6px; }
        #KsLocalAiSearch130 [data-ks-advisor-criteria] .ks-guide-chip { margin: 0; min-height: 44px; max-width: 100%; overflow-wrap: anywhere; }
        #KsLocalAiSearch130 .ks-guide-output { margin-top: 12px; }
        #KsLocalAiSearch130[data-ks-guide-state="idle"] .ks-guide-output { margin-top: 0; }
        #KsLocalAiSearch130[data-ks-guide-state="idle"] .ks-guide-status:not(:empty) { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
        #KsLocalAiSearch130 .ks-guide-output:has(.ks-guide-status:empty):not(:has([data-ks-guide-results] > *, [data-ks-guide-recovery] > *)) { margin-top: 0; }
        #KsLocalAiSearch130 .ks-guide-card { padding: 14px; gap: 6px; border-radius: 10px; }
        #KsLocalAiSearch130 .ks-guide-card [data-ks-guide-compare-key] { min-height: 20px; }
        #KsLocalAiSearch130 .ks-guide-question { margin: 10px 0; padding: 12px; }
        #KsLocalAiSearch130 .ks-guide-compare-differences { display: grid; gap: 8px; padding: 12px; background: #f8fafc; border: 1px solid #d4dce5; border-radius: 8px; }
        #KsLocalAiSearch130 .ks-guide-compare-details { margin-top: 12px; }
        #KsLocalAiSearch130 .ks-guide-compare-details > summary { cursor: pointer; }
        #KsLocalAiSearch130 .ks-guide-compare-names { margin: 0; padding-left: 22px; }
        #KsLocalAiSearch130 .ks-guide-compare-names .ks-guide-product-link { display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; line-height: 22px; }
        #KsLocalAiSearch130 [hidden] { display: none !important; }
        /* KS-A04-GUIDE-CLS-1A: con il JavaScript acceso la guida nasce con l'altezza che ha quando e collegata (data-ks-guide-bound), cosi la pagina non scatta quando parte lo script.
           Modulo: spazio riservato ma invisibile e non raggiungibile (visibility). Riserva per chi non ha JavaScript: fuori dal flusso. home-default.js mette data-ks-guide-failed se la guida
           non si collega e allora la riserva torna visibile; il blocco <noscript> sotto fa lo stesso senza JavaScript. */
        #KsLocalAiSearch130:not([data-ks-guide-bound]):not([data-ks-guide-failed]) [data-ks-guide-fields][hidden] { display: block !important; visibility: hidden; }
        #KsLocalAiSearch130:not([data-ks-guide-bound]):not([data-ks-guide-failed]) .ks-guide-fallback-departments,
        #KsLocalAiSearch130:not([data-ks-guide-bound]):not([data-ks-guide-failed]) .ks-guide-next { display: none; }
        @media (min-width: 768px) {
            #KsLocalAiSearch130 .ks-ai130-brain { display: grid; grid-template-columns: minmax(0,1fr) minmax(0,1.3fr); gap: 4px 24px; align-items: center; }
            #KsLocalAiSearch130 h2 { grid-column: 1; }
            #KsLocalAiSearch130 #ksGuideIntro { grid-column: 1; align-self: start; }
            #KsLocalAiSearch130 [data-ks-guide-fields] { grid-column: 2; grid-row: 1 / span 2; }
        }
        @media (max-width: 430px) {
            #KsLocalAiSearch130 .ks-ai130-shell { padding: 14px; }
            #KsLocalAiSearch130 .ks-guide-toolbar { column-gap: 12px; }
            #KsLocalAiSearch130 .ks-guide-advanced > summary { max-width: 112px; }
        }
    </style>
    <style id="ksHomeAdaptiveExperienceStyles">
        .ks-home-adaptive-intro .ks-home-intro-actions { display: flex; flex-wrap: wrap; gap: 10px; }
        .ks-home-adaptive-intro .ks-home-intro-actions .tf-btn { min-width: 44px; min-height: 44px; }
        .ks-home-adaptive-intro .ks-home-intro-actions .tf-btn.btn-line { background: transparent; color: var(--main, #333e48); padding: 10px 12px; }
        .ks-home-adaptive-intro .ks-home-intro-actions .tf-btn.btn-line:hover { border-color: var(--primary-2, #D80027); color: var(--primary-2, #D80027); }
        .ks-home-adaptive-discovery:focus,
        .ks-home-direct-categories:focus { outline: 3px solid var(--main, #333e48); outline-offset: -3px; }
        .ks-home-adaptive-discovery,
        .ks-home-direct-categories { scroll-margin-top: 24px; }
        @media (max-width: 575.98px) {
            .ks-home-adaptive-intro .ks-home-intro-actions { width: 100%; }
            .ks-home-adaptive-intro .ks-home-intro-actions > .tf-btn:first-child { flex-basis: 100%; }
            .ks-home-adaptive-intro .ks-home-intro-actions > .btn-line { flex: 1 1 140px; }
        }
    </style>
    <style id="ksHomeSideBannerStyles">
        /* HOME-SIDE-BANNERS-1A: i laterali sono annunci completi (600x300 con il loro testo): immagine intera con le misure reali, testo sotto,
           mai sopra. Classi proprie: nessuna regola del tema o di theme-overrides.css (cover, assoluto, min-height, pulsante bianco) le raggiunge. */
        body.ks-page-home #ksHomePage .ks-home-side-promos { align-items: stretch; }
        body.ks-page-home #ksHomePage .ks-home-side-card { display: flex; flex-direction: column; min-width: 0; overflow: hidden; border: 1px solid #e5e7eb; border-radius: 6px; background: #fff; }
        body.ks-page-home #ksHomePage .ks-home-side-media { display: block; position: static; line-height: 0; background: #fff; }
        body.ks-page-home #ksHomePage .ks-home-side-media img { display: block; width: 100%; max-width: 100%; height: auto; object-fit: contain; transform: none; }
        body.ks-page-home #ksHomePage .ks-home-side-media img.ks-home-hero-img-unsized { aspect-ratio: 2 / 1; }
        body.ks-page-home #ksHomePage .ks-home-side-body { display: flex; flex: 1 1 auto; flex-direction: column; align-items: flex-start; gap: 6px; position: static; padding: 12px 14px 14px; }
        body.ks-page-home #ksHomePage .ks-home-side-title,
        body.ks-page-home #ksHomePage .ks-home-side-copy { display: -webkit-box; max-width: 100%; margin: 0; overflow: hidden; overflow-wrap: anywhere; -webkit-line-clamp: 2; -webkit-box-orient: vertical; }
        body.ks-page-home #ksHomePage .ks-home-side-title { color: #1d2733; font-size: 16px; font-weight: 600; line-height: 1.3; }
        body.ks-page-home #ksHomePage .ks-home-side-copy { color: #4b5563; font-size: 14px; line-height: 1.4; }
        body.ks-page-home #ksHomePage .ks-home-side-cta { margin-top: auto; min-height: 44px; }
        body.ks-page-home #ksHomePage .ks-home-side-cta:focus-visible { outline: 3px solid #1d2733; outline-offset: 3px; }
        body.ks-page-home #ksHomePage .ks-home-side-media:focus-visible { outline: 3px solid #1d2733; outline-offset: -3px; }
    </style>
    <style id="ksHomeBannerSlotStyles">
        /* SITE-BANNER-SLOTS-1A: sottotitolo della slide visibile anche sul telefono (due righe, tre dal tablet in su). Posizione 4: due riquadri
           sotto la slide, immagine intera con le misure reali e testo sotto, mai sopra. Classi proprie: nessuna regola della slide li raggiunge. */
        body.ks-page-home #ksHomePage .ks-home-hero-area .ks-home-hero-copy { display: -webkit-box; margin: 0; overflow: hidden; overflow-wrap: anywhere; -webkit-line-clamp: 2; -webkit-box-orient: vertical; }
        body.ks-page-home #ksHomePage .ks-home-pair-grid { display: grid; grid-template-columns: minmax(0, 1fr); gap: 16px; }
        body.ks-page-home #ksHomePage .ks-home-pair-card { display: flex; flex-direction: column; min-width: 0; overflow: hidden; border: 1px solid #e5e7eb; border-radius: 6px; background: #fff; }
        body.ks-page-home #ksHomePage .ks-home-pair-media { display: block; line-height: 0; background: #fff; }
        body.ks-page-home #ksHomePage .ks-home-pair-media img { display: block; width: 100%; max-width: 100%; height: auto; object-fit: contain; }
        body.ks-page-home #ksHomePage .ks-home-pair-media img.ks-home-pair-img-unsized { aspect-ratio: 2 / 1; }
        body.ks-page-home #ksHomePage .ks-home-pair-body { display: flex; flex: 1 1 auto; flex-direction: column; align-items: flex-start; gap: 6px; padding: 12px 14px 14px; }
        body.ks-page-home #ksHomePage .ks-home-pair-title,
        body.ks-page-home #ksHomePage .ks-home-pair-copy { display: -webkit-box; max-width: 100%; margin: 0; overflow: hidden; overflow-wrap: anywhere; -webkit-line-clamp: 2; -webkit-box-orient: vertical; }
        body.ks-page-home #ksHomePage .ks-home-pair-title { color: #1d2733; font-size: 16px; font-weight: 600; line-height: 1.3; }
        body.ks-page-home #ksHomePage .ks-home-pair-copy { color: #4b5563; font-size: 14px; line-height: 1.4; }
        body.ks-page-home #ksHomePage .ks-home-pair-cta { margin-top: auto; min-height: 44px; }
        body.ks-page-home #ksHomePage .ks-home-pair-cta:focus-visible { outline: 3px solid #1d2733; outline-offset: 3px; }
        body.ks-page-home #ksHomePage .ks-home-pair-media:focus-visible { outline: 3px solid #1d2733; outline-offset: -3px; }
        @media (min-width: 576px) {
            body.ks-page-home #ksHomePage .ks-home-hero-area .ks-home-hero-copy { -webkit-line-clamp: 3; }
            body.ks-page-home #ksHomePage .ks-home-pair-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
            body.ks-page-home #ksHomePage .ks-home-pair-card:only-child { grid-column: 1 / -1; justify-self: center; width: 100%; max-width: 600px; }
        }
    </style>
    <style id="ksHomeCatalogDiscoveryStyles">
        body.ks-page-home .ks-home-main .ks-home-catalog-discovery .flat-title > .tf-btn {
            box-sizing: border-box;
            min-width: 44px;
            min-height: 44px;
        }

        body.ks-page-home .ks-home-main .ks-home-catalog-discovery .flat-title > .tf-btn:focus-visible {
            outline: 3px solid currentColor;
            outline-offset: 3px;
        }
    </style>
    <style id="ksHomeDirectCategoryStyles">
        body.ks-page-home .ks-home-main .ks-home-direct-category-list {
            display: grid;
            grid-template-columns: repeat(2, minmax(0, 1fr));
            gap: 10px;
            margin: 0;
            padding: 0;
            list-style: none;
        }
        body.ks-page-home .ks-home-main .ks-home-direct-category-list > li { min-width: 0; }
        body.ks-page-home .ks-home-main .ks-home-direct-category-link {
            box-sizing: border-box;
            display: grid;
            grid-template-columns: minmax(0, 1fr) 16px;
            grid-template-rows: auto 1fr;
            gap: 6px 8px;
            width: 100%;
            height: 100%;
            min-width: 44px;
            min-height: 80px;
            padding: 10px 12px;
            border: 1px solid #e3e7ed;
            border-radius: 8px;
            background: #fff;
            color: #222a35;
            box-shadow: 0 2px 6px rgba(34, 42, 53, .04);
            text-align: left;
            text-decoration: none;
            white-space: normal;
            overflow-wrap: anywhere;
            touch-action: manipulation;
            transition: border-color 160ms ease, background-color 160ms ease, box-shadow 160ms ease;
        }
        body.ks-page-home .ks-home-main .ks-home-direct-category-link:hover,
        body.ks-page-home .ks-home-main .ks-home-direct-category-link:focus-visible {
            border-color: var(--primary-2, #D80027);
            background: #fffafb;
            box-shadow: 0 3px 10px rgba(34, 42, 53, .08);
        }
        body.ks-page-home .ks-home-main .ks-home-direct-category-link:active {
            background: #fff1f4;
            box-shadow: none;
        }
        body.ks-page-home .ks-home-main .ks-home-direct-category-link:focus-visible {
            outline: 3px solid var(--primary-2, #D80027);
            outline-offset: 3px;
        }
        body.ks-page-home .ks-home-main .ks-home-direct-category-name {
            grid-column: 1 / -1;
            min-width: 0;
            font-size: 14px;
            font-weight: 600;
            line-height: 20px;
        }
        body.ks-page-home .ks-home-main .ks-home-direct-category-sector {
            align-self: end;
            display: -webkit-box;
            min-width: 0;
            overflow: hidden;
            color: #66717f;
            font-size: 12px;
            line-height: 16px;
            -webkit-box-orient: vertical;
            -webkit-line-clamp: 2;
        }
        body.ks-page-home .ks-home-main .ks-home-direct-category-arrow {
            align-self: end;
            margin-bottom: 2px;
            color: var(--primary-2, #D80027);
            font-size: 14px;
            line-height: 16px;
        }
        @media (min-width: 1200px) {
            body.ks-page-home .ks-home-main .ks-home-direct-category-list { grid-template-columns: repeat(4, minmax(0, 1fr)); }
        }
        @media (prefers-reduced-motion: reduce) {
            body.ks-page-home .ks-home-main .ks-home-direct-category-link { transition: none; }
        }
    </style>
    <style id="ksHomeDealProgressStyles">
        /* HOME-DEAL-PROGRESS-1A: barra delle vendite nelle occasioni. */
        body.ks-page-home .ks-home-deals .ks-deal-card .product-progress-sale.ks-deal-progress {
            display: grid;
            gap: 6px;
            margin-top: 0;
            min-height: 0;
            font-size: 12px;
            font-weight: 600;
            color: #333;
        }
        body.ks-page-home .ks-home-deals .ks-deal-progress__head,
        body.ks-page-home .ks-home-deals .ks-deal-progress__numbers {
            display: flex;
            justify-content: space-between;
            align-items: baseline;
            gap: 8px;
            margin: 0;
        }
        body.ks-page-home .ks-home-deals .ks-deal-progress__head strong { color: var(--primary, #D80027); font-weight: 700; }
        body.ks-page-home .ks-home-deals .ks-deal-progress__numbers p { margin: 0; color: #555; }
        body.ks-page-home .ks-home-deals .ks-deal-progress__numbers .fw-bold { color: #111; }
        body.ks-page-home .ks-home-deals .ks-deal-card .ks-deal-progress .ks-deal-progress__track {
            height: 8px;
            border-radius: 999px;
            background: #e9ecef;
            overflow: hidden;
        }
        body.ks-page-home .ks-home-deals .ks-deal-card .ks-deal-progress .ks-deal-progress__bar {
            height: 100%;
            border-radius: 999px;
            background: var(--primary, #D80027);
        }
        body.ks-page-home .ks-home-deals .swiper-wrapper { align-items: stretch; }
        body.ks-page-home .ks-home-deals .swiper-slide { height: auto; display: flex; }
        body.ks-page-home .ks-home-deals .swiper-slide > .ks-deal-card { flex: 1 1 auto; height: auto; }
        /* Scheda compatta (richiesta del PO del 2026-11-19): nessuno spazio riservato vuoto fra categoria, titolo, prezzo e disponibilita.
           Questo blocco si carica PRIMA di theme-overrides.css: ogni regola ha un selettore piu specifico di quella che sostituisce.
           Effetto voluto: in una fila la scheda con il prezzo a quantita ha la disponibilita piu in basso delle altre; il piede resta in fondo. */
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .card-product-info { gap: 8px !important; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .ks-deal-slot--category { min-height: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .ks-deal-slot--category .ks-card-category { height: auto !important; min-height: 0 !important; margin: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .name-product { margin-bottom: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .ks-deal-slot--price .ks-home-price-stack { min-height: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .ks-deal-slot--price .ks-deal-price-amount-slot { min-height: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .ks-deal-slot--price .ks-deal-price-tier-slot { min-height: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .price-wrap.ks-home-price-slot { height: auto; min-height: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .ks-deal-slot--availability { min-height: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .ks-deal-slot--availability .ks-availability { margin-top: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .ks-deal-slot--countdown { min-height: 0; }
        body.ks-page-home #ksHomePage .ks-home-deals .ks-deal-card .box-infor-detail { gap: 8px !important; padding-top: 4px; }
        /* Fine scheda compatta */
        @media (forced-colors: active) {
            body.ks-page-home .ks-home-deals .ks-deal-card .ks-deal-progress .ks-deal-progress__track { border: 1px solid CanvasText; }
            body.ks-page-home .ks-home-deals .ks-deal-card .ks-deal-progress .ks-deal-progress__bar { background: Highlight; }
        }
    </style>
    <style id="ksHomeOffersHandoffStyles">
        body.ks-page-home .ks-home-main .ks-home-offers-catalog-link {
            min-width: 44px;
            min-height: 44px;
            max-width: 100%;
            white-space: normal;
        }
        body.ks-page-home .ks-home-main .ks-home-offers-catalog-link:focus-visible {
            outline: 3px solid var(--primary-2, #D80027);
            outline-offset: 3px;
            transition: none;
        }
    </style>
    <style id="ksHomeCarouselControlStyles">
        /* HOME-CAROUSEL-CONTROLS-1A - frecce e pallini dei caroselli comodi da toccare (06/12/2026).
           Prima frecce 16x16 (10x16 la precedente) e pallini 8x8 (10x10 da 768), passo 18 px. Frecce: 44x44 a ogni larghezza, cerchio
           come i pulsanti tondi delle schede (ONSUS ha la stessa variante a 45 px); nessun display, cosi .swiper-button-lock di Swiper
           le nasconde ancora quando non c'e nulla da scorrere. Pallini (anche le Marche, visibili pure sul computer): area 24x24 con il
           padding, punto visibile invariato (content-box: Bootstrap mette border-box su tutto e il punto sparirebbe), anello del focus
           dentro l'area (la fila sta in .swiper, che taglia cio che esce). La fila cresce di 8 px sotto 768 e di 6 da 768. */
        body.ks-page-home #ksHomePage .flat-title .box-btn-slide > .nav-swiper {
            flex: 0 0 44px;
            width: 44px;
            height: 44px;
            align-items: center;
            justify-content: center;
            border: 1px solid var(--line, #e1e1e1);
            border-radius: 50%;
            background-color: #fff;
            touch-action: manipulation;
        }
        body.ks-page-home #ksHomePage .sw-dot-default {
            gap: 0;
            margin-top: 8px;
        }
        body.ks-page-home #ksHomePage .sw-dot-default .swiper-pagination-bullet {
            box-sizing: content-box;
            padding: 8px;
            background-clip: content-box;
            outline-offset: -2px;
            touch-action: manipulation;
        }
        @media (min-width: 768px) {
            body.ks-page-home #ksHomePage .sw-dot-default .swiper-pagination-bullet {
                padding: 7px;
            }
        }
        /* Colori forzati: lo sfondo sparisce e il tema disegna il bordo sul pallino, che ora sarebbe di 24 px: il bordo va sul punto. */
        @media (forced-colors: active) {
            body.ks-page-home #ksHomePage .sw-dot-default .swiper-pagination-bullet {
                border: 0;
            }
            body.ks-page-home #ksHomePage .sw-dot-default .swiper-pagination-bullet::after {
                content: "";
                position: absolute;
                inset: 8px;
                box-sizing: border-box;
                border: 1px solid ButtonText;
                border-radius: 100px;
            }
            body.ks-page-home #ksHomePage .sw-dot-default .swiper-pagination-bullet-active::after {
                border: 3px solid Highlight;
            }
        }
        @media (forced-colors: active) and (min-width: 768px) {
            body.ks-page-home #ksHomePage .sw-dot-default .swiper-pagination-bullet::after {
                inset: 7px;
            }
        }
        /* /HOME-CAROUSEL-CONTROLS-1A */
    </style>
    <style id="ksHomeHeroRotationStyles">
        /* HOME-HERO-ROTATION-1A - i banner in alto scorrono tutti (08/12/2026). Barra sotto il banner: freccia, punti, freccia, Pausa/Avvia.
           Prima dell'avvio di Swiper la barra occupa gia il suo spazio ma resta invisibile (e fuori dal Tab): nessun salto della pagina.
           Le slide prendono l'altezza della piu alta; il riquadro del banner la riempie, cosi il bordo non lascia vuoti sotto i testi corti. */
        body.ks-page-home #ksHomePage .ks-home-hero-area .ks-home-hero-slider .swiper-slide {
            height: auto;
        }
        body.ks-page-home #ksHomePage .ks-home-hero-area .ks-home-hero-slider .swiper-slide > .ks-home-hero-banner {
            height: 100%;
        }
        body.ks-page-home #ksHomePage .ks-home-hero-slider .ks-hero-controls {
            display: flex;
            align-items: center;
            justify-content: center;
            gap: 8px;
            min-height: 44px;
            margin-top: 8px;
            visibility: hidden;
        }
        body.ks-page-home #ksHomePage .ks-home-hero-slider.swiper-initialized .ks-hero-controls {
            visibility: visible;
        }
        body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-nav,
        body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-toggle {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            flex: 0 0 auto;
            height: 44px;
            margin: 0;
            padding: 0;
            border: 1px solid var(--line, #e1e1e1);
            border-radius: 22px;
            background-color: #fff;
            color: #1d2733;
            font: inherit;
            cursor: pointer;
            touch-action: manipulation;
        }
        body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-nav {
            width: 44px;
        }
        body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-toggle {
            gap: 6px;
            min-width: 44px;
            padding: 0 14px;
            font-size: 14px;
            font-weight: 600;
        }
        body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-nav:focus-visible,
        body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-toggle:focus-visible {
            outline: 3px solid #1d2733;
            outline-offset: -3px;
        }
        body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-pagination {
            position: static;
            display: flex;
            align-items: center;
            justify-content: center;
            flex-wrap: wrap;
            width: auto;
            margin-top: 0;
        }
        /* Icona disegnata: due barre (Pausa) o triangolo (Avvia). */
        body.ks-page-home #ksHomePage .ks-hero-toggle-icon {
            display: inline-block;
            box-sizing: border-box;
            width: 10px;
            height: 12px;
            border-left: 3px solid currentColor;
            border-right: 3px solid currentColor;
        }
        body.ks-page-home #ksHomePage .ks-hero-toggle[data-ks-hero-state="paused"] .ks-hero-toggle-icon {
            width: 0;
            height: 0;
            border-top: 6px solid transparent;
            border-bottom: 6px solid transparent;
            border-left: 10px solid currentColor;
            border-right: 0;
        }
        @media (prefers-reduced-motion: reduce) {
            body.ks-page-home #ksHomePage .ks-home-hero-slider .swiper-wrapper {
                transition-duration: 0ms;
            }
        }
        @media (forced-colors: active) {
            body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-nav,
            body.ks-page-home #ksHomePage .ks-hero-controls .ks-hero-toggle {
                border-color: ButtonText;
            }
        }
        /* /HOME-HERO-ROTATION-1A */
    </style>
    <noscript><style>
        #KsLocalAiSearch130:not([data-ks-guide-bound]):not([data-ks-guide-failed]) [data-ks-guide-fields][hidden] { display: none !important; }
        #KsLocalAiSearch130:not([data-ks-guide-bound]):not([data-ks-guide-failed]) .ks-guide-fallback-departments,
        #KsLocalAiSearch130:not([data-ks-guide-bound]):not([data-ks-guide-failed]) .ks-guide-next { display: block; }
    </style></noscript>
</asp:Content>

<asp:Content ID="cntMain" ContentPlaceHolderID="MainContent" runat="server">

    <section id="ksHomePage"
             class="ks-home-main"
             data-ks-async-cart-endpoint="<%= ResolveUrl("~/catalog_cart_async.aspx") %>"
             data-ks-async-cart-token="<%= System.Web.HttpUtility.HtmlAttributeEncode(HomeAsyncCartToken) %>">
        <div id="ksHomeCartStatus"
             class="visually-hidden"
             role="status"
             aria-live="polite"
             aria-atomic="true"
             data-ks-async-cart-status></div>

    <section id="HomeHeroSection" runat="server" class="ks-home-hero-area ks-home-hero-mode-full">
        <div class="container">
            <div id="HomeHeroShell" runat="server" class="ks-home-hero-grid ks-home-hero-mode-full ks-home-has-promos">
                <div class="wrap-item-1 ks-home-departments-panel">
                    <asp:Panel ID="HomeHeroDepartmentsPanel" runat="server" CssClass="nav-category-wrap tf-nav-menu ks-home-departments-list">
                        <div class="main-nav category-menu active-item">
                            <h6 class="fw-semibold title nav-title btn-active d-flex align-items-center gap-2 mb-0">
                                <i class="icon-menu-dots" aria-hidden="true"></i>
                                <span>Tutti i settori</span>
                            </h6>
                            <ul class="menu-category-list" role="menu">
                                <asp:Repeater ID="rptHeroDepartments" runat="server" EnableViewState="false">
                                    <ItemTemplate>
                                        <li class="menu-item" role="none">
                                            <a href='<%# Eval("DefaultUrl") %>' class="item-link body-text-3" role="menuitem">
                                                <span class="ks-home-menu-link">
                                                    <span class="ks-home-menu-thumb">
                                                        <%# RenderHomeSectorMedia(Eval("ImgUrl"), Eval("Descrizione")) %>
                                                    </span>
                                                    <span class="ks-home-menu-title"><%# SafeText(Eval("Descrizione")) %></span>
                                                    <span class="ks-home-menu-arrow"><i class="icon-arrow-right-lg" aria-hidden="true"></i></span>
                                                </span>
                                            </a>
                                        </li>
                                    </ItemTemplate>
                                </asp:Repeater>
                            </ul>
                        </div>
                    </asp:Panel>
                </div>

                <div id="HeroSliderWrap" runat="server" class="wrap-item-2 ks-home-main-hero">
                    <div id="Slide_Show_Container" runat="server" class="swiper ks-home-hero-slider">
                        <div class="swiper-wrapper">
                            <asp:Repeater ID="rptHeroSlides" runat="server" EnableViewState="false">
                                <ItemTemplate>
                                    <div class="swiper-slide">
                                        <%-- HOME-REDESIGN-2A: il banner e un annuncio gia completo, con il suo testo: l'immagine si mostra intera (nessun ritaglio, nessun velo)
                                             e il nostro testo sta accanto o sotto, mai sopra. width/height reali dal file, contro lo spostamento del layout. --%>
                                        <div class="ks-home-hero-banner ks-home-hero-panel"<%# BannerIdAttribute(Eval("BannerId")) %>>
                                            <%-- HOME-HERO-ROTATION-1A: tutti i banner scorrono; un solo h1 e una sola immagine prioritaria (il primo banner),
                                                 link e immagini codificati negli attributi (un apostrofo nel Link del gestionale chiudeva l'attributo). --%>
                                            <%-- HOME-BANNER-TARGET-1A: il collegamento segue il gestionale (No Link = nessun collegamento, Link Esterno = nuova scheda);
                                                 link calcolato una volta nel code-behind, tag e attributi codificati da StorefrontBannerLinkPolicy. --%>
                                            <%# BannerMediaOpenTag(Eval("LinkMode"), Eval("LinkUrl"), Eval("Caption"), "ks-home-hero-media") %>
                                                <img <%# HeroImageSizeAttributes(Eval("Image")) %> <%# HeroImageLoadingAttributes(Container.ItemIndex) %> decoding="async" src='<%# SafeText(HeroImageSrc(Eval("Image"))) %>' alt='<%# SafeText(Eval("Caption")) %>' />
                                            <%# BannerMediaCloseTag(Eval("LinkMode")) %>
                                            <div class="ks-home-hero-content d-flex flex-column gap-2">
                                                <p class="caption fw-semibold ks-home-hero-eyebrow mb-0"><%# SafeText(Eval("Eyebrow")) %></p>
                                                <asp:PlaceHolder runat="server" Visible='<%# Container.ItemIndex = 0 %>'><h1 class="fw-semibold ks-home-hero-title mb-0"><%# SafeText(Eval("Caption")) %></h1></asp:PlaceHolder>
                                                <asp:PlaceHolder runat="server" Visible='<%# Container.ItemIndex > 0 %>'><p class="fw-semibold ks-home-hero-title mb-0"><%# SafeText(Eval("Caption")) %></p></asp:PlaceHolder>
                                                <asp:PlaceHolder runat="server" Visible='<%# Not String.IsNullOrWhiteSpace(Convert.ToString(Eval("Description"))) %>'>
                                                    <p class="body-text ks-home-hero-copy mb-0"><%# SafeText(Eval("Description")) %></p>
                                                </asp:PlaceHolder>
                                                <asp:PlaceHolder runat="server" Visible='<%# BannerHasLink(Eval("LinkMode")) %>'>
                                                <div class="ks-home-hero-actions d-flex align-items-center gap-2 mt-2">
                                                    <a href='<%# SafeText(Eval("LinkUrl")) %>' class="tf-btn btn-large animate-btn bg-primary text-white"<%# BannerTargetAttributes(Eval("LinkMode")) %>>
                                                        <span><%# SafeText(Eval("CtaText")) %></span><%# BannerNewTabHint(Eval("LinkMode")) %>
                                                    </a>
                                                </div>
                                                </asp:PlaceHolder>
                                            </div>
                                        </div>
                                    </div>
                                </ItemTemplate>
                            </asp:Repeater>
                        </div>
                        <%-- Barra in flusso sotto il banner (mai sopra l'immagine o il testo), resa solo con piu banner; invisibile e fuori dal Tab finche
                             Swiper non aggiunge swiper-initialized: lo spazio e gia riservato, nessun salto della pagina. --%>
                        <div id="HeroControls" runat="server" class="ks-hero-controls" Visible="false">
                            <button type="button" class="ks-hero-nav ks-hero-prev" aria-label="Banner precedente"><i class="icon-arrow-left-lg" aria-hidden="true"></i></button>
                            <div class="ks-hero-pagination sw-dot-default"></div>
                            <button type="button" class="ks-hero-nav ks-hero-next" aria-label="Banner successivo"><i class="icon-arrow-right-lg" aria-hidden="true"></i></button>
                            <button type="button" class="ks-hero-toggle" aria-label="Metti in pausa i banner" data-ks-hero-state="running"><span class="ks-hero-toggle-icon" aria-hidden="true"></span><span class="ks-hero-toggle-text" aria-hidden="true">Pausa</span></button>
                        </div><!-- /HeroControls -->
                    </div>
                </div>

                <asp:Panel ID="HeroSideWrap" runat="server" CssClass="wrap-item-3 ks-home-side-promos" Visible="false">
                    <asp:Repeater ID="rptSideBanners" runat="server" EnableViewState="false">
                        <ItemTemplate>
                            <div class="ks-home-side-card">
                                <a href='<%# SafeText(Eval("LinkUrl")) %>' class="ks-home-side-media" aria-label='<%# SafeText(Eval("Title")) %>'>
                                    <img <%# HeroImageSizeAttributes(Eval("Image")) %> loading="lazy" decoding="async" src='<%# SafeText(HeroImageSrc(Eval("Image"))) %>' alt='<%# SafeText(Eval("Title")) %>' />
                                </a>
                                <div class="ks-home-side-body">
                                    <p class="ks-home-side-title"><%# SafeText(Eval("Title")) %></p>
                                    <asp:PlaceHolder runat="server" Visible='<%# Not String.IsNullOrWhiteSpace(Convert.ToString(Eval("Description"))) %>'>
                                        <p class="ks-home-side-copy"><%# SafeText(Eval("Description")) %></p>
                                    </asp:PlaceHolder>
                                    <a href='<%# SafeText(Eval("LinkUrl")) %>' class="tf-btn btn-line ks-home-side-cta"><span>Scopri ora</span></a>
                                </div>
                            </div>
                        </ItemTemplate>
                    </asp:Repeater>
                </asp:Panel>
            </div>
        </div>
    </section>

    <section id="HomeIntroSection" runat="server" visible="false" class="ks-home-section ks-home-adaptive-intro" aria-labelledby="ksHomeIntroTitle">
        <div class="container">
            <div class="ks-home-intro-panel">
                <div class="box-title">
                    <p class="caption fw-semibold mb-2">Il nostro negozio online</p>
                    <h1 id="ksHomeIntroTitle" class="fw-semibold"><asp:Literal ID="litHomeIntroName" runat="server" Mode="Encode" /></h1>
                    <p class="body-text mb-0"><asp:Literal ID="litHomeIntroDescription" runat="server" Mode="Encode" /></p>
                </div>
                <div class="box-btn ks-home-intro-actions">
                    <a href="articoli.aspx" class="tf-btn btn-large"><span>Esplora il catalogo</span><i class="icon-arrow-right-lg" aria-hidden="true"></i></a>
                    <a id="HomeIntroBrowseLink" runat="server" visible="false" class="tf-btn btn-line"><span id="HomeIntroBrowseLabel" runat="server"></span><i class="icon-arrow-right-lg" aria-hidden="true"></i></a>
                    <% If Not PricesReserved Then %><a href="#KsLocalAiSearch130" class="tf-btn btn-line"><span>Guida agli acquisti</span><i class="icon-arrow-right-lg" aria-hidden="true"></i></a><% End If %>
                </div>
            </div>
        </div>
    </section>

    <%-- SITE-BANNER-SLOTS-1A: posizione 4 del gestionale. Due riquadri affiancati (uno sopra l'altro sul telefono), al massimo i primi due
         banner visibili con il file presente; spenta se non ce ne sono. Collegamento e pulsante seguono il gestionale come per la slide. --%>
    <section id="HomePairSection" runat="server" visible="false" class="ks-home-section ks-home-pair" aria-label="In evidenza">
        <div class="container">
            <div class="ks-home-pair-grid">
                <asp:Repeater ID="rptPairBanners" runat="server" EnableViewState="false">
                    <ItemTemplate>
                        <div class="ks-home-pair-card"<%# BannerIdAttribute(Eval("BannerId")) %>>
                            <%# BannerMediaOpenTag(Eval("LinkMode"), Eval("LinkUrl"), Eval("Caption"), "ks-home-pair-media") %>
                                <img <%# PairImageSizeAttributes(Eval("Image")) %> loading="lazy" decoding="async" src='<%# SafeText(PairImageSrc(Eval("Image"))) %>' alt='<%# SafeText(Eval("Caption")) %>' />
                            <%# BannerMediaCloseTag(Eval("LinkMode")) %>
                            <div class="ks-home-pair-body">
                                <p class="ks-home-pair-title"><%# SafeText(Eval("Caption")) %></p>
                                <asp:PlaceHolder runat="server" Visible='<%# Not String.IsNullOrWhiteSpace(Convert.ToString(Eval("Description"))) %>'>
                                    <p class="ks-home-pair-copy"><%# SafeText(Eval("Description")) %></p>
                                </asp:PlaceHolder>
                                <asp:PlaceHolder runat="server" Visible='<%# BannerHasLink(Eval("LinkMode")) %>'>
                                    <a href='<%# SafeText(Eval("LinkUrl")) %>' class="tf-btn btn-line ks-home-pair-cta"<%# BannerTargetAttributes(Eval("LinkMode")) %>><span><%# SafeText(Eval("CtaText")) %></span><%# BannerNewTabHint(Eval("LinkMode")) %></a>
                                </asp:PlaceHolder>
                            </div>
                        </div>
                    </ItemTemplate>
                </asp:Repeater>
            </div>
        </div>
    </section>

    <section id="HomeMainCategoriesSection" runat="server" class="ks-home-section ks-home-categories ks-home-adaptive-discovery" aria-labelledby="ksHomeDepartmentsTitle" tabindex="-1">
        <div class="container">
            <div class="flat-title wow fadeInUp" data-wow-delay="0s">
                <div>
                    <h5 id="ksHomeDepartmentsTitle" class="fw-semibold">Esplora i reparti</h5>
                    <p class="body-text-3 text-main-2 mb-0">Esplora i settori del catalogo e trova rapidamente ciò che cerchi.</p>
                </div>
                <a id="HomeCategoriesCatalogLink" runat="server" href="articoli.aspx" class="tf-btn btn-line">
                    <span>Vai al catalogo</span>
                </a>
            </div>
            <div class="ks-home-category-grid">
                <asp:Repeater ID="rptHomeMainCategories" runat="server" EnableViewState="false">
                    <ItemTemplate>
                        <a href='<%# Eval("DefaultUrl") %>' class="ks-home-category-card">
                            <span class="ks-home-category-media">
                                <%# RenderHomeSectorMedia(Eval("ImgUrl"), Eval("Descrizione")) %>
                            </span>
                            <span class="ks-home-category-title"><%# SafeText(Eval("Descrizione")) %></span>
                            <span class="ks-home-category-link">Scopri reparto</span>
                        </a>
                    </ItemTemplate>
                </asp:Repeater>
            </div>
        </div>
    </section>

    <section id="HomeDirectCategoriesSection" runat="server" visible="false" class="ks-home-section ks-home-direct-categories" aria-labelledby="ksHomeDirectCategoriesTitle" tabindex="-1">
        <div class="container">
            <div class="flat-title">
                <h5 id="ksHomeDirectCategoriesTitle" class="fw-semibold">Esplora le categorie</h5>
            </div>
            <ul class="ks-home-direct-category-list">
                <asp:Repeater ID="rptHomeDirectCategories" runat="server" EnableViewState="false">
                    <ItemTemplate>
                        <li>
                            <a href='<%# SafeText(ResolveUrl(Convert.ToString(Eval("DefaultUrl")))) %>' class="ks-home-direct-category-link">
                                <span class="ks-home-direct-category-name"><%# SafeText(Eval("Name")) %></span>
                                <span class="ks-home-direct-category-sector"><%# SafeText(Eval("SectorName")) %></span>
                                <i class="icon-arrow-right-lg ks-home-direct-category-arrow" aria-hidden="true"></i>
                            </a>
                        </li>
                    </ItemTemplate>
                </asp:Repeater>
            </ul>
        </div>
    </section>

    <section id="HomeCatalogDiscoverySection" runat="server" visible="false" class="ks-home-section ks-home-featured ks-home-catalog-discovery">
        <div class="container">
            <div class="flat-title">
                <h5 class="fw-semibold">Dal nostro catalogo</h5>
                <a href="articoli.aspx" class="tf-btn btn-line"><span>Esplora tutto il catalogo</span></a>
            </div>
            <div class="ks-home-product-grid">
                <asp:Repeater ID="rptHomeCatalogDiscovery" runat="server" EnableViewState="false">
                    <ItemTemplate>
                        <%# RenderGridCard(Container.DataItem) %>
                    </ItemTemplate>
                </asp:Repeater>
            </div>
        </div>
    </section>

    <section id="HomeOffersSection" runat="server" class="ks-home-section ks-home-deals">
        <div class="container">
            <div class="flat-title pb-8 wow fadeInUp" data-wow-delay="0s">
                <div>
                    <h5 class="fw-semibold text-primary flat-title-has-icon">
                        <span class="icon"><i class="icon-fire tf-ani-tada"></i></span><span>Occasione Imperdibile</span>
                    </h5>
                    <p class="body-text-3 text-main-2 mb-0">Promozioni e occasioni disponibili nel catalogo.<asp:Literal ID="litHomeOffersVatNote" runat="server" Mode="Encode" /></p>
                </div>
                <div class="d-flex flex-wrap align-items-center gap-10 mw-100">
                    <a href="articoli.aspx?inpromo=1" class="tf-btn btn-line ks-home-offers-catalog-link">
                        <span>Scopri le offerte</span><i class="icon-arrow-right-lg" aria-hidden="true"></i>
                    </a>
                    <div class="box-btn-slide relative">
                        <div class="swiper-button-prev nav-swiper nav-prev-products"><i class="icon-arrow-left-lg"></i></div>
                        <div class="swiper-button-next nav-swiper nav-next-products"><i class="icon-arrow-right-lg"></i></div>
                    </div>
                </div>
            </div>
            <asp:Panel ID="HomeOffersSliderWrap" runat="server" CssClass="box-btn-slide-2 sw-nav-effect">
                <div class="swiper tf-sw-products slider-thumb-deal" data-preview="4" data-tablet="3" data-mobile-sm="2" data-mobile="1" data-space-lg="30" data-space-md="20" data-space="15" data-pagination="1" data-pagination-sm="2" data-pagination-md="3" data-pagination-lg="4">
                    <div class="swiper-wrapper">
                        <asp:Repeater ID="rptDealOfDay" runat="server" EnableViewState="false">
                            <ItemTemplate>
                                <div class="swiper-slide">
                                    <%# RenderDealCard(Container.DataItem) %>
                                </div>
                            </ItemTemplate>
                        </asp:Repeater>
                    </div>
                    <div class="d-flex d-lg-none sw-dot-default sw-pagination-products justify-content-center"></div>
                </div>
            </asp:Panel>
        </div>
    </section>

    <% If Not PricesReserved Then %>
    <section id="KsLocalAiSearch130" class="ks-ai130-section ks-home-section ks-home-ai-search ks-guide-premium" aria-labelledby="ksGuideTitle" tabindex="-1" data-ks-guide-endpoint="<%= ResolveUrl("~/search_suggest.aspx") %>" data-ks-guide-base="<%= ResolveUrl("~/") %>">
        <div class="container">
            <div class="ks-ai130-shell">
                <div class="ks-ai130-brain">
                    <h2 id="ksGuideTitle">Non sai quale scegliere?</h2>
                    <label id="ksGuideIntro" for="ksGuideQuery">Quale prodotto vuoi confrontare? Ti aiutiamo a scegliere tra i risultati del catalogo.</label>
                    <fieldset class="ks-guide-fields" data-ks-guide-fields hidden disabled>
                        <legend class="visually-hidden">Guida alla scelta dei prodotti</legend>
                        <div class="ks-guide-entry-row">
                            <input id="ksGuideQuery" type="search" maxlength="80" autocomplete="off" placeholder="Tipo di prodotto o marca" aria-describedby="ksGuideLimit ksGuideHandoff" />
                            <button type="button" class="ks-guide-primary" data-ks-guide-prepare>Aiutami a scegliere</button>
                        </div>
                        <p id="ksGuideHandoff" class="ks-guide-hint" data-ks-guide-handoff hidden></p>
                        <div class="ks-guide-toolbar">
                            <button type="button" class="ks-guide-path" data-ks-guide-mode="guided2" aria-pressed="false">Scegli per caratteristiche</button>
                            <button type="button" class="ks-guide-path" data-ks-guide-mode="guided" aria-pressed="true" hidden>Torna alla ricerca guidata</button>
                            <details class="ks-guide-advanced" data-ks-guide-advanced>
                                <summary data-ks-guide-settings-summary>Preferenze</summary>
                                <div class="ks-guide-advanced-body">
                        <label for="ksGuideGoal">Quale esigenza vuoi risolvere? <span>(facoltativo)</span></label>
                        <textarea id="ksGuideGoal" rows="2" maxlength="160" autocomplete="off" placeholder="Descrivi il tuo obiettivo, senza dati personali" aria-describedby="ksGuideGoalHelp"></textarea>
                        <p id="ksGuideGoalHelp" class="ks-guide-hint">Puoi iniziare con «Cerco …» e aggiungere preferenze separate da punto e virgola, come «solo disponibili» o «prima i meno costosi». La proposta richiede la tua conferma.</p>
                        <button type="button" class="ks-guide-edit" data-ks-guide-understand>Chiarisci il mio bisogno</button>
                        <div data-ks-guide-interpretation aria-live="polite"></div>
                        <label for="ksGuideDetail">Vuoi aggiungere un dettaglio? <span>(facoltativo)</span></label>
                        <input id="ksGuideDetail" type="text" maxlength="80" autocomplete="off" placeholder="Altre parole da cercare nel catalogo" aria-describedby="ksGuideLimit ksGuideHandoff" />
                        <p id="ksGuideLimit" class="ks-guide-hint">Prodotto e dettaglio: massimo 80 caratteri in tutto. Le parole orientano la ricerca, senza provare compatibilità o caratteristiche tecniche. Non inserire dati personali.</p>
                        <asp:Panel ID="HomeAiExamplesPanel" runat="server" CssClass="ks-guide-departments" Visible="false">
                            <p id="ksGuideDepartmentsLabel">Limita a un reparto <span>(facoltativo)</span></p>
                            <div class="ks-guide-choices" role="group" aria-labelledby="ksGuideDepartmentsLabel">
                                <button type="button" data-ks-guide-department="" aria-pressed="true">Tutti i reparti</button>
                                <asp:Repeater ID="rptHomeAiExamples" runat="server" EnableViewState="false">
                                    <ItemTemplate><button type="button" data-ks-guide-department='<%# SafeText(Eval("DefaultUrl")) %>' aria-pressed="false"><%# SafeText(Eval("Descrizione")) %></button></ItemTemplate>
                                </asp:Repeater>
                            </div>
                        </asp:Panel>
                        <label for="ksGuideBudget">Prezzo massimo per prodotto <span>(facoltativo)</span></label>
                        <input id="ksGuideBudget" type="text" inputmode="decimal" maxlength="11" autocomplete="off" placeholder="Senza limite" aria-describedby="ksGuideBudgetHelp" />
                        <p id="ksGuideBudgetHelp" class="ks-guide-hint">In euro, nel contesto IVA mostrato con i risultati. Ad esempio 500,50; senza separatori delle migliaia.</p>
                        <div class="ks-guide-brief-preview" data-ks-guide-draft-review aria-label="Bozza dei criteri, non ancora confermata"></div>
                        <div class="ks-guide-actions">
                            <button type="button" class="ks-guide-reset" data-ks-guide-reset>Ricomincia</button>
                            <button type="button" class="ks-guide-edit" data-ks-guide-undo disabled>Annulla ultima modifica</button>
                        </div>

                                    <div data-ks-guide-advanced-extra></div>
                                </div>
                            </details>
                        </div>
                        <div class="ks-guide-criteria-summary" data-ks-advisor-summary hidden role="region" aria-labelledby="ksGuideCriteriaTitle">
                            <h3 id="ksGuideCriteriaTitle">I tuoi criteri</h3>
                            <div data-ks-advisor-criteria aria-label="Requisiti confermati"></div>
                        </div>
                        <div data-ks-guide-mode-review class="ks-guide-mode-review" hidden aria-live="polite"></div>
                    </fieldset>
                </div>
                    <asp:Panel ID="HomeAiQuickLinksPanel" runat="server" CssClass="ks-guide-fallback-departments" Visible="false">
                        <p>Oppure esplora un reparto:</p>
                        <div class="ks-ai130-tools">
                            <asp:Repeater ID="rptHomeAiQuickLinks" runat="server" EnableViewState="false">
                                <ItemTemplate><a href='<%# SafeText(Eval("DefaultUrl")) %>'><%# SafeText(Eval("Descrizione")) %></a></ItemTemplate>
                            </asp:Repeater>
                        </div>
                    </asp:Panel>
                <div class="ks-guide-next">
                    <div data-ks-guide-summary hidden>
                        <h3>Criteri confermati</h3>
                        <div class="ks-guide-chips" data-ks-guide-chips aria-label="Preferenze confermate, seleziona per rimuovere"></div>
                        <fieldset class="ks-guide-fields" data-ks-guide-refine hidden disabled>
                            <legend>Affina la selezione</legend>
                            <div class="ks-guide-choices">
                                <button type="button" data-ks-guide-command="solo disponibili">Solo disponibili</button>
                                <button type="button" data-ks-guide-command="prima i meno costosi">Prima i meno costosi</button>
                            </div>
                            <label for="ksGuideCommand">Aggiungi una preferenza</label>
                            <input id="ksGuideCommand" type="text" maxlength="80" autocomplete="off" placeholder="Ad esempio: massimo 500 euro" aria-describedby="ksGuideCommandHelp" />
                            <p id="ksGuideCommandHelp" class="ks-guide-hint">Puoi indicare un prezzo massimo, la disponibilità o l'ordine dei prezzi. Per cambiare prodotto, usa la richiesta a sinistra o qui sopra.</p>
                            <button type="button" class="ks-guide-primary" data-ks-guide-apply>Applica preferenza</button>
                            <button type="button" class="ks-guide-edit" data-ks-guide-new-query hidden>Usa il testo come nuova ricerca</button>
                        </fieldset>
                    </div>
                    <div data-ks-guide-idle>
                        <h3>Una scelta alla volta</h3>
                        <p>Parti dal prodotto o da una categoria. Se conosci solo l'obiettivo, precisa prima le parole da cercare. Poi valuta i dati disponibili e apri la scheda della variante scelta.</p>
                    </div>
                    <a href="<%= ResolveUrl("~/articoli.aspx") %>" class="ks-guide-catalog-fallback">Esplora tutto il catalogo</a>
                    <div data-ks-advisor-panel hidden>
                        <p class="ks-guide-hint">Conferma la ricerca o scegli un reparto per scoprire le caratteristiche utilizzabili. I requisiti obbligatori richiedono dati noti: un dato mancante non vale come conferma.</p>
                        <details>
                            <summary class="ks-guide-edit">Imposta un requisito o una preferenza</summary>
                            <fieldset class="ks-guide-fields" data-ks-advisor-controls disabled>
                                <legend class="visually-hidden">Criteri sulle caratteristiche</legend>
                                <label for="ksAdvisorAttribute">Caratteristica</label><select id="ksAdvisorAttribute"><option value="">Scegli una caratteristica</option></select>
                                <label for="ksAdvisorOperator">Confronto</label><select id="ksAdvisorOperator"></select>
                                <label for="ksAdvisorValue">Valore osservato</label><select id="ksAdvisorValue"></select>
                                <label for="ksAdvisorNumber" hidden>Valore numerico richiesto</label><input id="ksAdvisorNumber" type="text" inputmode="decimal" maxlength="40" autocomplete="off" hidden />
                                <label for="ksAdvisorPriority">Importanza</label><select id="ksAdvisorPriority"><option value="soft">Preferenza</option><option value="hard">Requisito obbligatorio</option></select>
                                <button type="button" class="ks-guide-edit" data-ks-advisor-add>Conferma criterio</button>
                            </fieldset>
                        </details>
                    </div>
                    <p><a href="<%= ResolveUrl("~/Contattaci.aspx") %>" class="ks-guide-catalog-fallback" data-ks-guide-contact>Hai bisogno di un consiglio? Contattaci</a></p>
                    <noscript><p>La ricerca guidata richiede JavaScript. Puoi usare il catalogo e i link ai reparti.</p></noscript>
                </div>
                <div class="ks-guide-output" data-ks-guide-output hidden>
                    <p id="ksGuideStatus" class="ks-guide-status" data-ks-guide-status role="status" aria-live="polite" aria-atomic="true"></p>
                    <div data-ks-guide-recovery></div>
                    <div data-ks-guide-results></div>
                    <div data-ks-guide-comparison></div>
                </div>
            </div>
        </div>
    </section>
    <% End If %>

    <section id="HomeFeaturedProductsSection" runat="server" class="ks-home-section ks-home-featured">
        <div class="container">
            <div class="flat-title wow fadeInUp" data-wow-delay="0s">
                <div>
                    <h5 class="fw-semibold">Novità e arrivi</h5>
                    <p class="body-text-3 text-main-2 mb-0">Nuovi articoli da scoprire e prodotti in arrivo.</p>
                </div>
                <div class="d-flex flex-wrap align-items-center gap-10 mw-100">
                    <a href="articoli.aspx" class="tf-btn btn-line">
                        <span>Esplora il catalogo</span>
                    </a>
                    <div class="box-btn-slide relative">
                        <div class="swiper-button-prev nav-swiper nav-prev-products"><i class="icon-arrow-left-lg"></i></div>
                        <div class="swiper-button-next nav-swiper nav-next-products"><i class="icon-arrow-right-lg"></i></div>
                    </div>
                </div>
            </div>
            <%-- HOME-REDESIGN-2A: una sola fila scorrevole, come «I piu scelti» (prima due righe da quattro sul desktop). --%>
            <div class="swiper tf-sw-products ks-home-featured-rail" data-preview="4" data-tablet="3" data-mobile-sm="3" data-mobile="2" data-space-lg="30" data-space-md="15" data-space="15" data-pagination="2" data-pagination-sm="3" data-pagination-md="3" data-pagination-lg="4">
                <div class="swiper-wrapper">
                    <asp:Repeater ID="rptHomeFeaturedProducts" runat="server" EnableViewState="false">
                        <ItemTemplate>
                            <div class="swiper-slide">
                                <%# RenderGridCard(Container.DataItem) %>
                            </div>
                        </ItemTemplate>
                    </asp:Repeater>
                </div>
                <div class="d-flex d-lg-none sw-dot-default sw-pagination-products justify-content-center"></div>
            </div>
        </div>
    </section>

    <section id="HomeWidePromoSection" runat="server" visible="false" class="ks-home-section ks-home-wide-promo">
        <div class="container">
            <div class="ks-home-wide-promo-inner">
                <div class="ks-home-wide-promo-copy">
                    <p class="caption text-primary fw-semibold mb-2">Esplora il catalogo</p>
                    <div class="mb-0">
                        <h5 class="fw-semibold mb-2">Continua a esplorare il catalogo</h5>
                        <p class="body-text-3 text-main-2 mb-0">Consulta il catalogo completo o contattaci per informazioni.</p>
                    </div>
                </div>
                <div class="ks-home-wide-promo-actions d-flex align-items-center gap-2">
                    <a href="articoli.aspx" class="tf-btn btn-line"><span>Vai al catalogo</span></a>
                    <a href="Contattaci.aspx" class="tf-btn btn-line"><span>Contattaci</span></a>
                </div>
            </div>
        </div>
    </section>

    <section id="HomeLegacyBestSection" runat="server" visible="false" class="ks-home-section ks-home-best-section">
        <div class="container">
            <div class="flat-title wow fadeInUp" data-wow-delay="0s">
                <h5 class="fw-semibold"><asp:Literal ID="litHomeBestSellerTitle" runat="server" Mode="Encode" Text="I più scelti dai clienti" /></h5>
                <div class="box-btn-slide relative">
                    <div class="swiper-button-prev nav-swiper nav-prev-products"><i class="icon-arrow-left-lg"></i></div>
                    <div class="swiper-button-next nav-swiper nav-next-products"><i class="icon-arrow-right-lg"></i></div>
                </div>
            </div>
            <div class="swiper tf-sw-products" data-preview="4" data-tablet="3" data-mobile-sm="3" data-mobile="2" data-space-lg="30" data-space-md="15" data-space="15" data-pagination="2" data-pagination-sm="3" data-pagination-md="3" data-pagination-lg="4" data-grid="1" data-grid-mobile="1">
                <div class="swiper-wrapper">
                    <asp:Repeater ID="rptBestSeller" runat="server" EnableViewState="false">
                        <ItemTemplate>
                            <div class="swiper-slide">
                                <%# RenderGridCard(Container.DataItem) %>
                            </div>
                        </ItemTemplate>
                    </asp:Repeater>
                </div>
                <div class="d-flex d-lg-none sw-dot-default sw-pagination-products justify-content-center"></div>
            </div>
        </div>
    </section>

    <section id="HomeRecentlyViewedSection" runat="server" ClientIDMode="Static" visible="false" class="ks-home-section ks-home-recent-section ks-home-chosen-section d-none"
             data-ks-limit="10"
             data-ks-server-fallback="1"
             data-ks-authoritative-only="1"
             data-ks-placeholder="<%= ThemeManager.PlaceholderProductImageUrl() %>">
        <div class="container">
            <div class="flat-title wow fadeInUp" data-wow-delay="0s">
                <h5 class="fw-semibold">Visti di recente</h5>
                <div class="box-btn-slide relative">
                    <div class="swiper-button-prev nav-swiper nav-prev-products ks-rv-prev"><i class="icon-arrow-left-lg"></i></div>
                    <div class="swiper-button-next nav-swiper nav-next-products ks-rv-next"><i class="icon-arrow-right-lg"></i></div>
                </div>
            </div>
            <div class="swiper tf-sw-products ks-recently-viewed-swiper" data-preview="5" data-tablet="4" data-mobile-sm="3" data-mobile="2" data-space-lg="30" data-space-md="20" data-space="15" data-pagination="2" data-pagination-sm="3" data-pagination-md="4" data-pagination-lg="5">
                <div class="swiper-wrapper" data-ks-recent-items>
                    <asp:Repeater ID="rptRecentlyViewed" runat="server" EnableViewState="false">
                        <ItemTemplate>
                            <div class="swiper-slide">
                                <%# RenderGridCard(Container.DataItem) %>
                            </div>
                        </ItemTemplate>
                    </asp:Repeater>
                </div>
                <div class="d-flex d-lg-none sw-dot-default sw-pagination-products justify-content-center"></div>
            </div>
        </div>
    </section>

    <section id="HomeTrustSection" runat="server" class="ks-home-section ks-home-trust-section">
        <div class="container">
            <div class="ks-home-trust-panel">
                <div class="ks-home-trust-copy">
                    <p class="caption text-primary fw-semibold mb-2">Chi siamo</p>
                    <div class="mb-0">
                        <h5 class="fw-semibold mb-2"><asp:Literal ID="litHomeCompanyName" runat="server" Mode="Encode" /></h5>
                        <p class="body-text-3 text-main-2 mb-0"><asp:Literal ID="litHomeCompanyDescription" runat="server" Mode="Encode" /></p>
                    </div>
                    <div class="d-flex flex-wrap gap-2 mt-3">
                        <a href="articoli.aspx" class="tf-btn btn-line"><span>Esplora il catalogo</span></a>
                        <a href="Contattaci.aspx" class="tf-btn btn-line"><span>Contattaci</span></a>
                    </div>
                </div>
            </div>
        </div>
    </section>

    <section id="HomeBrandsSection" runat="server" class="ks-home-section ks-home-brands">
        <div class="container">
            <div class="flat-title wow fadeInUp" data-wow-delay="0s"><h5>Marche del catalogo</h5></div>
            <div class="swiper ks-home-brands" data-preview="6" data-tablet="4" data-mobile-sm="3" data-mobile="2" data-space-lg="30" data-space-md="20" data-space="15">
                <div class="swiper-wrapper">
                    <asp:Repeater ID="rptBrands" runat="server" EnableViewState="false">
                        <ItemTemplate>
                            <div class="swiper-slide">
                                <a href='<%# BrandLink(Eval("id"), Eval("link")) %>' class="brand-item ks-home-brand-item" title='<%# SafeText(Eval("Descrizione")) %>'>
                                    <span class="ks-home-brand-media"><img class="lazyload" loading="lazy" decoding="async" src='<%# BrandImage(Eval("img")) %>' data-src='<%# BrandImage(Eval("img")) %>' alt='<%# SafeText(Eval("Descrizione")) %>' /></span>
                                </a>
                            </div>
                        </ItemTemplate>
                    </asp:Repeater>
                </div>
                <div class="sw-dot-default ks-home-brands-pagination"></div>
            </div>
        </div>
    </section>

    <asp:Panel ID="HomePriceDisplayNote" runat="server" CssClass="container text-center py-3" Visible="false">
        <p class="body-text-3 text-main-2 mb-0"><asp:Literal ID="litHomePriceDisplayLabel" runat="server" /></p>
    </asp:Panel>

    </section>

</asp:Content>

<asp:Content ID="cntScripts" ContentPlaceHolderID="ScriptsContent" runat="server">
    <script src="<%= ThemeManager.Asset("js/keepstore-product.js") %>?v=20261225-hidden-prices-1a"></script>
    <script src="<%= ThemeManager.Asset("js/keepstore-recently-viewed.js") %>?v=20261206-carousel-keys1a"></script>
    <script src="<%= ThemeManager.Asset("js/ks-shopping-guide.js") & "?v=20261208-low-stock-text" %>"></script>
    <script src="<%= ThemeManager.Asset("js/home-default.js") & "?v=20261208-hero-rotation1a" %>"></script>
    <script src="<%= ThemeManager.Asset("js/banner-click.js") & "?v=20261223-click1a" %>" data-endpoint="<%= ResolveUrl("~/banner-click.ashx") %>" defer></script>
</asp:Content>
