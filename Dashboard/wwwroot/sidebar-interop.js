// Sidebar Interop Module
// Handles viewport detection, body scroll lock, focus management, and escape key

window.sidebarInterop = {
    // Viewport detection
    getViewportInfo: function () {
        const width = window.innerWidth;
        const isMobileOrTablet = width <= 1000;
        return {
            IsMobileOrTablet: isMobileOrTablet,
            Width: width,
            Height: window.innerHeight
        };
    },

    // Body scroll lock
    _scrollPosition: 0,
    _originalOverflow: '',
    _originalPosition: '',

    lockBodyScroll: function () {
        const body = document.body;
        this._scrollPosition = window.scrollY || document.documentElement.scrollTop;
        this._originalOverflow = body.style.overflow;
        this._originalPosition = body.style.position;
        
        body.style.overflow = 'hidden';
        body.style.position = 'fixed';
        body.style.top = `-${this._scrollPosition}px`;
        body.style.width = '100%';
        body.classList.add('sidebar-locked');
    },

    unlockBodyScroll: function () {
        const body = document.body;
        body.style.overflow = this._originalOverflow;
        body.style.position = this._originalPosition;
        body.style.top = '';
        body.style.width = '';
        body.classList.remove('sidebar-locked');
        window.scrollTo(0, this._scrollPosition);
    },

    // Focus management
    focusCloseButton: function () {
        const closeBtn = document.querySelector('.sidebar-close-btn');
        if (closeBtn) {
            closeBtn.focus();
        }
    },

    // Escape key handler
    _escapeHandler: null,
    _dotNetRef: null,
    _viewportQuery: null,
    _viewportHandler: null,

    setupEscapeHandler: function (dotNetRef) {
        this._dotNetRef = dotNetRef;
        this._escapeHandler = (event) => {
            if (event.key === 'Escape') {
                this._dotNetRef.invokeMethodAsync('HandleEscapeKey');
            }
        };
        document.addEventListener('keydown', this._escapeHandler);

        // Same breakpoint as getViewportInfo; fires only when it is crossed.
        this._viewportQuery = window.matchMedia('(max-width: 1000px)');
        this._viewportHandler = () => this._dotNetRef?.invokeMethodAsync('HandleViewportChange');
        this._viewportQuery.addEventListener('change', this._viewportHandler);
    },

    cleanup: function () {
        if (this._escapeHandler) {
            document.removeEventListener('keydown', this._escapeHandler);
            this._escapeHandler = null;
        }
        if (this._viewportHandler) {
            this._viewportQuery.removeEventListener('change', this._viewportHandler);
            this._viewportHandler = null;
            this._viewportQuery = null;
        }
        this._dotNetRef = null;
        this.unlockBodyScroll();
    }
};