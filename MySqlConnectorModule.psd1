@{
    # Module manifest for MySqlConnectorModule
    RootModule        = 'MySqlConnectorModule.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '61facce3-9662-4548-828c-f005e2e2ec22'
    Author            = 'MySqlConnector PowerShell Module'
    CompanyName       = 'Skryptek, LLC'
    Copyright         = '(c) Skryptek, LLC 2025. All rights reserved.'
    Description       = 'PowerShell module for MySQL database connectivity using MySqlConnector with proper connection management'
    
    # Minimum version of the PowerShell engine required
    PowerShellVersion = '5.1'
    
    # Functions to export from this module
    FunctionsToExport = @(
        'Connect-MySqlDatabase',
        'Disconnect-MySqlDatabase',
        'Invoke-MySqlQuery',
        'Invoke-MySqlNonQuery',
        'Test-MySqlConnection',
        'Get-MySqlConnectionInfo',
        'Invoke-MySqlTransaction',
        'Get-MySqlTables',
        'Get-MySqlTableSchema',
        'Use-MySqlQuery',
        'Use-MySqlNonQuery',
        'Use-MySqlTransaction',
        'Use-MySqlConnection'
    )
    
    # Cmdlets to export from this module
    CmdletsToExport   = @()
    
    # Variables to export from this module
    VariablesToExport = @()
    
    # Aliases to export from this module
    AliasesToExport   = @()
    
    # Private data to pass to the module specified in RootModule/ModuleToProcess
    PrivateData       = @{
        PSData = @{
            Tags         = @('MySQL', 'Database', 'Connector', 'SQL')
            LicenseUri   = ''
            ProjectUri   = ''
            IconUri      = ''
            ReleaseNotes = 'Initial release of MySqlConnector PowerShell module with connection management'
        }
    }
}
