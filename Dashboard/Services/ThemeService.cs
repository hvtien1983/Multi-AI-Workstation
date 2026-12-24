using Microsoft.JSInterop;

namespace Workstation.Dashboard.Services;

public enum ThemeMode
{
    Light,
    Dark,
    System
}

public class ThemeService
{
    private const string StorageKey = "workstation-theme";
    private ThemeMode _mode = ThemeMode.System;
    private bool _isDark = true;
    private bool _resolvedIsDark = true;
    private IJSRuntime? _jsRuntime;
    private bool _initialized = false;

    public ThemeMode Mode
    {
        get => _mode;
        private set
        {
            if (_mode != value)
            {
                _mode = value;
            }
        }
    }

    public bool IsDark => _resolvedIsDark;
    public bool SelectedIsDark => _isDark;

    public event Action? OnThemeChanged;

    public async Task InitializeAsync(IJSRuntime jsRuntime)
    {
        if (_initialized)
        {
            _jsRuntime = jsRuntime;
            await ApplyThemeAsync();
            return;
        }

        _jsRuntime = jsRuntime;
        try
        {
            var stored = await _jsRuntime.InvokeAsync<string?>("localStorage.getItem", StorageKey);
            if (Enum.TryParse<ThemeMode>(stored, out var parsed))
            {
                _mode = parsed;
            }
        }
        catch { }

        await ApplyThemeAsync();
        _initialized = true;
    }

    public async Task SetThemeAsync(ThemeMode mode)
    {
        _mode = mode;
        try
        {
            if (_jsRuntime != null)
            {
                await _jsRuntime.InvokeVoidAsync("localStorage.setItem", StorageKey, mode.ToString());
            }
        }
        catch { }

        await ApplyThemeAsync();
    }

    private async Task ApplyThemeAsync()
    {
        var prefersDark = false;
        if (_mode == ThemeMode.System)
        {
            try
            {
                if (_jsRuntime != null)
                {
                    prefersDark = await _jsRuntime.InvokeAsync<bool>("eval", "window.matchMedia('(prefers-color-scheme: dark)').matches");
                }
            }
            catch { }
        }

        _isDark = _mode == ThemeMode.Dark || (_mode == ThemeMode.System && prefersDark);
        _resolvedIsDark = _isDark;

        if (_jsRuntime != null)
        {
            try
            {
                await _jsRuntime.InvokeVoidAsync("eval", $"document.documentElement.setAttribute('data-theme', '{(_isDark ? "dark" : "light")}')");
            }
            catch { }
        }

        OnThemeChanged?.Invoke();
    }
}