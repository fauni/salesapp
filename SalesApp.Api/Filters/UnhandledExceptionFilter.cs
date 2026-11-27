using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace SalesApp.Api.Filters;

// Last-resort handler for exceptions no other filter handled (SapException is
// turned into 400/404/502 by SapExceptionFilter first). Logs it and returns a
// JSON 500 instead of IIS's empty body, so the app shows something useful.
// The exception type/message is included ONLY for Administrators — it helps
// diagnose a deployed server without access to its logs, and regular users
// never see internals.
public class UnhandledExceptionFilter : IExceptionFilter
{
    private readonly ILogger<UnhandledExceptionFilter> _logger;

    public UnhandledExceptionFilter(ILogger<UnhandledExceptionFilter> logger) => _logger = logger;

    public void OnException(ExceptionContext context)
    {
        var ex = context.Exception;
        // SapExceptionFilter owns these (whatever order filters run in).
        if (context.ExceptionHandled || ex is SalesApp.Core.Exceptions.SapException) return;

        var traceId = context.HttpContext.TraceIdentifier;
        _logger.LogError(ex, "Unhandled exception on {Method} {Path} (trace {TraceId})",
            context.HttpContext.Request.Method, context.HttpContext.Request.Path, traceId);

        var isAdmin = context.HttpContext.User.IsInRole("Administrator");
        var detail = isAdmin
            ? $"{ex.GetType().Name}: {ex.GetBaseException().Message}"
            : null;

        context.Result = new ObjectResult(new
        {
            message = "Unexpected server error.",
            sap = detail, // the app shows this as the error detail
            traceId
        })
        { StatusCode = StatusCodes.Status500InternalServerError };
        context.ExceptionHandled = true;
    }
}
