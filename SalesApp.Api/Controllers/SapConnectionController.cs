using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SalesApp.Api.DTOs;
using SalesApp.Core.Entities;
using SalesApp.Infrastructure.Catalog;
using SalesApp.Infrastructure.Persistence;
using SalesApp.Infrastructure.SapServiceLayer;
using SalesApp.Infrastructure.Settings;

namespace SalesApp.Api.Controllers;

// Admin-only view/edit of the global SAP Service Layer connection: BaseUrl,
// CompanyDb and the technical account, stored in Parameters
// ("Sap:ServiceLayer:*"). Credentials are encrypted with the same purpose
// string as everywhere else — "SalesApp.SapCredentials", never change it.
//
// Every save is verified first with a real SAP login (then Logout) against
// the NEW values, so a wrong URL/company/user is rejected with SAP's own
// error instead of breaking every user. After saving, all SAP sessions and
// SAP-derived caches are dropped so the next call uses the new connection.
[ApiController]
[Route("api/sap-connection")]
[Authorize(Roles = "Administrator")]
public class SapConnectionController : ControllerBase
{
    private const string BaseUrlKey = "Sap:ServiceLayer:BaseUrl";
    private const string CompanyDbKey = "Sap:ServiceLayer:CompanyDb";
    private const string UsernameKey = "Sap:ServiceLayer:Username";
    private const string PasswordKey = "Sap:ServiceLayer:Password";
    // Not a connection value, but a global SAP setting the same admin manages
    // here: which document the app creates (Orders / Quotations). Group
    // "Sales", so SapSessionManager (which loads Group "Sap") ignores it.
    private const string DocumentTypeKey = SalesDocumentSettings.ParameterKey;

    private readonly AppDbContext _db;
    private readonly IDataProtector _protector;
    private readonly SapSessionManager _sessionManager;
    private readonly IWarehouseCatalog _warehouseCatalog;
    private readonly ISalesDocumentSettings _docSettings;

    public SapConnectionController(
        AppDbContext db,
        IDataProtectionProvider dataProtectionProvider,
        SapSessionManager sessionManager,
        IWarehouseCatalog warehouseCatalog,
        ISalesDocumentSettings docSettings)
    {
        _db = db;
        _protector = dataProtectionProvider.CreateProtector("SalesApp.SapCredentials");
        _sessionManager = sessionManager;
        _warehouseCatalog = warehouseCatalog;
        _docSettings = docSettings;
    }

    // GET /api/sap-connection
    [HttpGet]
    public async Task<ActionResult<SapConnectionDto>> Get(CancellationToken ct)
    {
        var p = await LoadParamsAsync(ct);
        return Ok(ToDto(p));
    }

    // POST /api/sap-connection/test — tries the given values without saving.
    [HttpPost("test")]
    public async Task<IActionResult> Test(SapConnectionRequest request, CancellationToken ct)
    {
        var p = await LoadParamsAsync(ct);
        var (values, error) = Normalize(request, p);
        if (error != null) return BadRequest(new { message = error });

        var loginError = await TestAsync(values!, ct);
        if (loginError != null) return BadRequest(new { message = loginError });

        return Ok(new { message = "Connection OK." });
    }

    // PUT /api/sap-connection — tests the new values, then saves them.
    [HttpPut]
    public async Task<ActionResult<SapConnectionDto>> Update(SapConnectionRequest request, CancellationToken ct)
    {
        var p = await LoadParamsAsync(ct);
        var (values, error) = Normalize(request, p);
        if (error != null) return BadRequest(new { message = error });

        var loginError = await TestAsync(values!, ct);
        if (loginError != null) return BadRequest(new { message = loginError });

        var serverChanged =
            !string.Equals(values!.BaseUrl, p[BaseUrlKey].Value, StringComparison.OrdinalIgnoreCase)
            || !string.Equals(values.CompanyDb, p[CompanyDbKey].Value, StringComparison.OrdinalIgnoreCase);

        var now = DateTime.UtcNow;
        var userId = int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id)
            ? id
            : (int?)null;
        void Set(string key, string value)
        {
            p[key].Value = value;
            p[key].UpdatedAt = now;
            p[key].UpdatedById = userId;
        }

        Set(BaseUrlKey, values.BaseUrl);
        Set(CompanyDbKey, values.CompanyDb);
        Set(UsernameKey, _protector.Protect(values.Username));
        Set(PasswordKey, _protector.Protect(values.Password));
        Set(DocumentTypeKey, values.DocumentType);
        _db.Parameters.RemoveRange(_duplicates);
        await _db.SaveChangesAsync(ct);

        // Next orders call creates/lists the (possibly new) document type.
        _docSettings.Invalidate();

        // Every session (technical + SapAccounts) logs in again with the new
        // connection on its next call.
        _sessionManager.InvalidateConfig();
        if (serverChanged)
        {
            // Names cached from the previous server/company would be wrong.
            _warehouseCatalog.Invalidate();
            await _db.CatalogCache.ExecuteDeleteAsync(ct);
        }

        return Ok(ToDto(p));
    }

    // --- helpers ---

    private sealed record ConnectionValues(
        string BaseUrl, string CompanyDb, string Username, string Password, string DocumentType);

    // Trims/validates the request; a blank password means "keep the current one".
    private (ConnectionValues? Values, string? Error) Normalize(
        SapConnectionRequest request, IReadOnlyDictionary<string, Parameter> p)
    {
        var baseUrl = request.BaseUrl.Trim().TrimEnd('/');
        var companyDb = request.CompanyDb.Trim();
        var username = request.Username.Trim();

        if (!Uri.TryCreate(baseUrl, UriKind.Absolute, out var uri)
            || (uri.Scheme != Uri.UriSchemeHttp && uri.Scheme != Uri.UriSchemeHttps))
            return (null, "BaseUrl must be an absolute http(s) URL, e.g. https://server:50000/b1s/v1.");
        if (companyDb.Length == 0) return (null, "CompanyDb is required.");
        if (username.Length == 0) return (null, "SAP username is required.");

        var password = string.IsNullOrEmpty(request.Password)
            ? Decrypt(p[PasswordKey].Value)
            : request.Password;
        if (string.IsNullOrEmpty(password)) return (null, "SAP password is required.");

        // Blank = keep the current one (or the default if never set).
        string documentType;
        if (string.IsNullOrWhiteSpace(request.DocumentType))
        {
            documentType = CurrentDocumentType(p).Key;
        }
        else if (SalesDocumentType.FromKey(request.DocumentType) is { } type)
        {
            documentType = type.Key;
        }
        else
        {
            return (null, "DocumentType must be Orders or Quotations.");
        }

        return (new ConnectionValues(baseUrl, companyDb, username, password, documentType), null);
    }

    // SAP's own login error (e.g. code 206 = invalid credentials, or the
    // company DB doesn't exist), or null if OK.
    private async Task<string?> TestAsync(ConnectionValues v, CancellationToken ct)
    {
        try
        {
            await _sessionManager.TestConnectionAsync(v.BaseUrl, v.CompanyDb, v.Username, v.Password, ct);
            return null;
        }
        catch (InvalidOperationException ex)
        {
            return ex.Message;
        }
        catch (HttpRequestException ex)
        {
            return $"Could not reach SAP Service Layer: {ex.Message}";
        }
        catch (TaskCanceledException) when (!ct.IsCancellationRequested)
        {
            return "Could not reach SAP Service Layer: the request timed out.";
        }
    }

    // Extra rows for the same key found by LoadParamsAsync — removed on save
    // so nothing can keep reading a stale copy.
    private readonly List<Parameter> _duplicates = new();

    // Tolerant on purpose: this screen is how an admin FIXES a broken
    // connection, so it must load even when the stored rows are messy.
    //  - Duplicate keys (hand-run deploy scripts): the most recent row wins.
    //  - A missing row is created (empty), as the seed would have.
    private async Task<Dictionary<string, Parameter>> LoadParamsAsync(CancellationToken ct)
    {
        var keys = new[] { BaseUrlKey, CompanyDbKey, UsernameKey, PasswordKey, DocumentTypeKey };
        var rows = await _db.Parameters.Where(x => keys.Contains(x.Key)).ToListAsync(ct);
        var map = new Dictionary<string, Parameter>(StringComparer.OrdinalIgnoreCase);
        _duplicates.Clear();
        foreach (var g in rows.GroupBy(x => x.Key, StringComparer.OrdinalIgnoreCase))
        {
            var ordered = g.OrderByDescending(x => x.UpdatedAt).ThenByDescending(x => x.Id).ToList();
            map[g.Key] = ordered[0];
            _duplicates.AddRange(ordered.Skip(1));
        }

        foreach (var key in keys.Where(k => !map.ContainsKey(k)))
        {
            var isDocType = key == DocumentTypeKey;
            var param = new Parameter
            {
                Key = key,
                // The document-type row doesn't exist in older databases:
                // created on first save with the original behavior (Orders).
                Value = isDocType ? SalesDocumentType.Default.Key : string.Empty,
                Group = isDocType ? SalesDocumentSettings.ParameterGroup : "Sap",
                Description = isDocType
                    ? "SAP document the app creates: Orders (Orden de venta) or Quotations (Oferta de venta)"
                    : null,
                IsEncrypted = key is UsernameKey or PasswordKey,
                UpdatedAt = DateTime.UtcNow
            };
            _db.Parameters.Add(param);
            map[key] = param;
        }
        return map;
    }

    // Null when the stored value can't be decrypted (encrypted with another
    // database's Data Protection keys, or saved in plain text by hand).
    private string? TryDecrypt(string value)
    {
        if (string.IsNullOrEmpty(value)) return value;
        try { return _protector.Unprotect(value); }
        catch (System.Security.Cryptography.CryptographicException) { return null; }
    }

    private string Decrypt(string value) => TryDecrypt(value) ?? string.Empty;

    private static SalesDocumentType CurrentDocumentType(IReadOnlyDictionary<string, Parameter> p) =>
        SalesDocumentType.FromKey(p[DocumentTypeKey].Value) ?? SalesDocumentType.Default;

    private SapConnectionDto ToDto(IReadOnlyDictionary<string, Parameter> p)
    {
        var username = TryDecrypt(p[UsernameKey].Value);
        var passwordOk = TryDecrypt(p[PasswordKey].Value) != null;
        return new SapConnectionDto
        {
            BaseUrl = p[BaseUrlKey].Value,
            CompanyDb = p[CompanyDbKey].Value,
            Username = username ?? string.Empty,
            // An undecryptable password counts as "not set": the admin must
            // type it again.
            HasPassword = passwordOk && !string.IsNullOrEmpty(p[PasswordKey].Value),
            DocumentType = CurrentDocumentType(p).Key,
            UpdatedAt = p.Values.Max(x => x.UpdatedAt),
            Warning = username == null || !passwordOk
                ? "The stored SAP username/password could not be decrypted. Enter them again and save."
                : null
        };
    }
}
