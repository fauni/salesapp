namespace SalesApp.Api.DTOs;

// Admin-only view/edit of the global SAP Service Layer connection (the
// "Sap:ServiceLayer:*" rows in Parameters). The password is write-only.

public class SapConnectionDto
{
    public string BaseUrl { get; set; } = string.Empty;     // e.g. https://192.168.1.50:50000/b1s/v1
    public string CompanyDb { get; set; } = string.Empty;
    public string Username { get; set; } = string.Empty;    // technical account (decrypted)
    public bool HasPassword { get; set; }
    public DateTime? UpdatedAt { get; set; }
    // Set when the stored credentials can't be decrypted — re-enter them.
    public string? Warning { get; set; }
}

public class SapConnectionRequest
{
    public string BaseUrl { get; set; } = string.Empty;
    public string CompanyDb { get; set; } = string.Empty;
    public string Username { get; set; } = string.Empty;
    // Null/empty = keep the current password.
    public string? Password { get; set; }
}
