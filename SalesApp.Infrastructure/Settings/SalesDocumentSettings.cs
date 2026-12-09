using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using SalesApp.Infrastructure.Persistence;

namespace SalesApp.Infrastructure.Settings;

// The SAP document the app creates and lists: Sales Orders or Sales
// Quotations. GLOBAL switch (client decision 2026-12-02), stored in
// Parameters as "Sales:DocumentType" = "Orders" | "Quotations" and edited by
// an admin on the "Conexión SAP" screen. Both are marketing documents with the
// same schema in Service Layer, so only these three values change.
public sealed record SalesDocumentType(
    string Key,             // value stored in Parameters
    string Entity,          // Service Layer entity set ("Orders")
    string DraftObjectCode, // Drafts.DocObjectCode filter value ("17")
    string DocObjectCode)   // DraftsService_SaveDraftToDocument value ("oOrders")
{
    public static readonly SalesDocumentType Orders = new("Orders", "Orders", "17", "oOrders");
    public static readonly SalesDocumentType Quotations = new("Quotations", "Quotations", "23", "oQuotations");

    public static readonly SalesDocumentType Default = Orders;

    public static IReadOnlyList<SalesDocumentType> All { get; } = new[] { Orders, Quotations };

    public static SalesDocumentType? FromKey(string? key) =>
        All.FirstOrDefault(t => string.Equals(t.Key, key?.Trim(), StringComparison.OrdinalIgnoreCase));
}

public interface ISalesDocumentSettings
{
    Task<SalesDocumentType> GetAsync(CancellationToken ct = default);
    void Invalidate();
}

// Singleton cache of the parameter, read on every orders call. The
// "Conexión SAP" save invalidates it; the TTL only covers hand edits in SQL.
// A missing or unknown value falls back to Orders (the original behavior).
public class SalesDocumentSettings : ISalesDocumentSettings
{
    public const string ParameterKey = "Sales:DocumentType";
    public const string ParameterGroup = "Sales";

    private static readonly TimeSpan Ttl = TimeSpan.FromMinutes(5);

    private readonly IServiceScopeFactory _scopeFactory;
    private readonly SemaphoreSlim _refreshLock = new(1, 1);

    private SalesDocumentType _current = SalesDocumentType.Default;
    private DateTime _loadedAtUtc = DateTime.MinValue;

    public SalesDocumentSettings(IServiceScopeFactory scopeFactory) => _scopeFactory = scopeFactory;

    public async Task<SalesDocumentType> GetAsync(CancellationToken ct = default)
    {
        if (IsFresh) return _current;

        await _refreshLock.WaitAsync(ct);
        try
        {
            if (IsFresh) return _current;

            using var scope = _scopeFactory.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            // Most recent row wins if the key was duplicated (same rule as
            // the rest of Parameters).
            var value = await db.Parameters.AsNoTracking()
                .Where(p => p.Key == ParameterKey)
                .OrderByDescending(p => p.UpdatedAt).ThenByDescending(p => p.Id)
                .Select(p => p.Value)
                .FirstOrDefaultAsync(ct);

            _current = SalesDocumentType.FromKey(value) ?? SalesDocumentType.Default;
            _loadedAtUtc = DateTime.UtcNow;
            return _current;
        }
        finally
        {
            _refreshLock.Release();
        }
    }

    public void Invalidate() => _loadedAtUtc = DateTime.MinValue;

    private bool IsFresh => DateTime.UtcNow - _loadedAtUtc < Ttl;
}
