using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.DataProtection.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using SalesApp.Api.Services;
using SalesApp.Core.Interfaces;
using SalesApp.Infrastructure.Catalog;
using SalesApp.Infrastructure.Persistence;
using SalesApp.Infrastructure.SapServiceLayer;
using System.Text;

var builder = WebApplication.CreateBuilder(args);

// --- Database ---
// The client's production database runs below compatibility level 130, where
// EF Core 8's default translation of `list.Contains(x.Col)` (OPENJSON ... WITH)
// fails with "Incorrect syntax near the keyword 'WITH'". Telling EF the real
// level makes it emit a plain IN (...) instead. Override per server with
// "Database:CompatibilityLevel" (e.g. 160) if it's ever upgraded.
var sqlCompatibilityLevel = builder.Configuration.GetValue("Database:CompatibilityLevel", 120);
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseSqlServer(
        builder.Configuration.GetConnectionString("Default"),
        sql => sql.UseCompatibilityLevel(sqlCompatibilityLevel)));

// --- Data Protection (encrypts Parameters.Value; keys persisted in DB, not local disk) ---
builder.Services.AddDataProtection()
    .PersistKeysToDbContext<AppDbContext>()
    .SetApplicationName("SalesApp");

// --- SAP Service Layer integration ---
builder.Services.AddSingleton<SapSessionManager>();
// Which SAP account each call logs in as — from the caller's JWT.
builder.Services.AddHttpContextAccessor();
builder.Services.AddSingleton<ISapAccountContext, SalesApp.Api.Auth.SapAccountContext>();
builder.Services.AddHttpClient("SapServiceLayer")
    .ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler
    {
        // Uncomment only if the client's Service Layer uses a self-signed certificate:
        ServerCertificateCustomValidationCallback = (msg, cert, chain, errors) => true
    });
builder.Services.AddHttpClient<ISapServiceLayerClient, SapClient>("SapServiceLayer");

// Scoped: depends on AppDbContext (scoped). Reads CatalogCache + resolves SAP
// catalog names for the customer-detail endpoint only.
builder.Services.AddScoped<ICatalogResolverService, CatalogResolverService>();

// Singleton: in-memory map of all SAP warehouses (code -> name), refreshed
// every few hours. Joins warehouse names into the item catalog.
builder.Services.AddSingleton<IWarehouseCatalog, WarehouseCatalog>();

// Singleton: in-memory copy of the AllowedWarehouses table (global list of
// warehouses orders may use). Filters item stock + validates order lines.
builder.Services.AddSingleton<IAllowedWarehouses, AllowedWarehouses>();

// Singleton: which SAP document the app creates/lists (Orders or Quotations),
// from Parameters "Sales:DocumentType". Global, edited on "Conexión SAP".
builder.Services.AddSingleton<
    SalesApp.Infrastructure.Settings.ISalesDocumentSettings,
    SalesApp.Infrastructure.Settings.SalesDocumentSettings>();

// --- App services ---
builder.Services.AddScoped<TokenService>();

// --- JWT authentication ---
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = builder.Configuration["Jwt:Issuer"],
            ValidAudience = builder.Configuration["Jwt:Audience"],
            IssuerSigningKey = new SymmetricSecurityKey(
                Encoding.UTF8.GetBytes(builder.Configuration["Jwt:Key"]!))
        };
    });
builder.Services.AddAuthorization();

builder.Services.AddControllers(options =>
{
    // Maps SapException -> proper HTTP status for every controller.
    options.Filters.Add<SalesApp.Api.Filters.SapExceptionFilter>();
    // Anything else -> JSON 500 (with the exception detail for admins only).
    options.Filters.Add<SalesApp.Api.Filters.UnhandledExceptionFilter>();
});
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

var app = builder.Build();

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseHttpsRedirection();
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();

app.Run();