using Microsoft.AspNetCore.Components;
using Workstation.Dashboard.Services;

namespace Workstation.Dashboard.Components;

/// <summary>Re-renders when the theme changes; the layout cannot refresh parameterless children.</summary>
public abstract class ThemeAwareComponent : ComponentBase, IDisposable
{
    [Inject] private ThemeService Themes { get; set; } = default!;

    protected override void OnInitialized() => Themes.OnThemeChanged += Refresh;

    public virtual void Dispose() => Themes.OnThemeChanged -= Refresh;

    private void Refresh() => _ = InvokeAsync(StateHasChanged);
}
