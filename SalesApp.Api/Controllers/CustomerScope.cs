using System.Security.Claims;

namespace SalesApp.Api.Controllers;

// Which SAP customers the caller may see and order for (client decisions
// 2026-11-04 / 2026-11-09): a rep with a SAP salesperson code only gets the
// customers assigned to it (OCRD.SlpCode = the user's SalesEmployeeCode,
// from the JWT).
//   - Administrator          -> all customers
//   - rep with a code        -> only customers with that SalesPersonCode
//   - rep without a code     -> all customers (changed 2026-11-09, was none)
//   - rep with an unusable code (not a positive number) -> none, so a typo
//     never silently widens access
// Customers with no salesperson in SAP (-1) are visible to Administrators
// and to users without a code.
public readonly record struct CustomerScope(bool All, int? SalesPersonCode)
{
    public bool None => !All && SalesPersonCode is null;

    public static CustomerScope For(ClaimsPrincipal user)
    {
        if (user.IsInRole("Administrator")) return new(true, null);

        var claim = user.FindFirst("salesEmployeeCode")?.Value;
        if (string.IsNullOrWhiteSpace(claim)) return new(true, null);

        return int.TryParse(claim, out var code) && code > 0
            ? new(false, code)
            : new(false, null);
    }

    // OData condition to AND into a BusinessPartners filter; null = no
    // restriction. Never called for None — callers short-circuit that case.
    public string? ODataFilter => All ? null : $"SalesPersonCode eq {SalesPersonCode}";

    public bool Allows(int? customerSalesPersonCode) =>
        All || (SalesPersonCode is int code && customerSalesPersonCode == code);
}
