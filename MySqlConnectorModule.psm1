# MySqlConnector PowerShell Module
# Provides functions for MySQL database connectivity with proper connection management

# Module-level variables
$script:MySqlConnections = @{}
$script:ModulePath = $PSScriptRoot

# Load required assemblies
try {
    # Load MySqlConnector and dependencies
    Add-Type -Path (Join-Path $script:ModulePath "MySqlConnector.dll")
    Add-Type -Path (Join-Path $script:ModulePath "System.Buffers.dll") -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $script:ModulePath "System.Memory.dll") -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $script:ModulePath "System.Numerics.Vectors.dll") -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $script:ModulePath "System.Runtime.CompilerServices.Unsafe.dll") -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $script:ModulePath "System.Threading.Tasks.Extensions.dll") -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $script:ModulePath "Microsoft.Bcl.AsyncInterfaces.dll") -ErrorAction SilentlyContinue
    Add-Type -Path (Join-Path $script:ModulePath "System.Diagnostics.DiagnosticSource.dll") -ErrorAction SilentlyContinue
    
    Write-Verbose "MySqlConnector assemblies loaded successfully"
}
catch {
    Write-Error "Failed to load MySqlConnector assemblies: $($_.Exception.Message)"
    return
}

# Connection cleanup function
function script:CleanupConnection {
    param([string]$ConnectionId)
    
    if ($script:MySqlConnections.ContainsKey($ConnectionId)) {
        try {
            $connection = $script:MySqlConnections[$ConnectionId]
            if ($connection.State -eq 'Open') {
                $connection.Close()
            }
            $connection.Dispose()
            $script:MySqlConnections.Remove($ConnectionId)
            Write-Verbose "Connection $ConnectionId cleaned up successfully"
        }
        catch {
            Write-Warning "Error cleaning up connection $ConnectionId`: $($_.Exception.Message)"
        }
    }
}

# Module cleanup when module is removed
$MyInvocation.MyCommand.ScriptBlock.Module.OnRemove = {
    foreach ($connectionId in $script:MySqlConnections.Keys) {
        script:CleanupConnection -ConnectionId $connectionId
    }
    Write-Verbose "All MySQL connections cleaned up on module removal"
}

<#
.SYNOPSIS
    Connects to a MySQL database and returns a connection identifier.

.DESCRIPTION
    Creates a new MySQL database connection using the provided connection string or parameters.
    Returns a connection identifier that can be used with other module functions.

.PARAMETER ConnectionString
    Complete MySQL connection string.

.PARAMETER Server
    MySQL server hostname or IP address.

.PARAMETER Database
    Database name to connect to.

.PARAMETER UserId
    Username for authentication.

.PARAMETER Password
    Password for authentication (use SecureString for security).

.PARAMETER Port
    MySQL server port (default: 3306).

.PARAMETER ConnectionTimeout
    Connection timeout in seconds (default: 30).

.PARAMETER ConnectionId
    Optional custom connection identifier. If not provided, a GUID will be generated.

.EXAMPLE
    $connId = Connect-MySqlDatabase -Server "localhost" -Database "testdb" -UserId "user" -Password (ConvertTo-SecureString "password" -AsPlainText -Force)

.EXAMPLE
    $connId = Connect-MySqlDatabase -ConnectionString "Server=localhost;Database=testdb;Uid=user;Pwd=password;"
#>
function Connect-MySqlDatabase {
    [CmdletBinding(DefaultParameterSetName = 'Parameters')]
    param(
        [Parameter(Mandatory = $true, ParameterSetName = 'ConnectionString')]
        [string]$ConnectionString,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Server,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Database,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$UserId,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [SecureString]$Password,
        
        [Parameter(ParameterSetName = 'Parameters')]
        [int]$Port = 3306,
        
        [Parameter()]
        [int]$ConnectionTimeout = 30,
        
        [Parameter()]
        [string]$ConnectionId = [System.Guid]::NewGuid().ToString()
    )
    
    try {
        # Build connection string if using parameters
        if ($PSCmdlet.ParameterSetName -eq 'Parameters') {
            $passwordPlainText = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto([System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password))
            $ConnectionString = "Server=$Server;Port=$Port;Database=$Database;Uid=$UserId;Pwd=$passwordPlainText;Connection Timeout=$ConnectionTimeout;"
            
            # Clear password from memory
            $passwordPlainText = $null
            [System.GC]::Collect()
        }
        
        # Create and open connection
        $connection = New-Object MySqlConnector.MySqlConnection($ConnectionString)
        $connection.Open()
        
        # Store connection
        $script:MySqlConnections[$ConnectionId] = $connection
        
        Write-Verbose "Successfully connected to MySQL database. Connection ID: $ConnectionId"
        return $ConnectionId
    }
    catch {
        Write-Error "Failed to connect to MySQL database: $($_.Exception.Message)"
        return $null
    }
}

<#
.SYNOPSIS
    Disconnects from a MySQL database.

.DESCRIPTION
    Closes and disposes of the specified MySQL database connection.

.PARAMETER ConnectionId
    The connection identifier returned by Connect-MySqlDatabase.

.EXAMPLE
    Disconnect-MySqlDatabase -ConnectionId $connId
#>
function Disconnect-MySqlDatabase {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConnectionId
    )
    
    if (-not $script:MySqlConnections.ContainsKey($ConnectionId)) {
        Write-Warning "Connection ID '$ConnectionId' not found"
        return
    }
    
    script:CleanupConnection -ConnectionId $ConnectionId
    Write-Verbose "Disconnected from MySQL database. Connection ID: $ConnectionId"
}

<#
.SYNOPSIS
    Executes a SELECT query against a MySQL database.

.DESCRIPTION
    Executes a SELECT query and returns the results as PowerShell objects.

.PARAMETER ConnectionId
    The connection identifier returned by Connect-MySqlDatabase.

.PARAMETER Query
    The SQL SELECT query to execute.

.PARAMETER Parameters
    Optional hashtable of parameters for parameterized queries.

.PARAMETER CommandTimeout
    Command timeout in seconds (default: 30).

.EXAMPLE
    $results = Invoke-MySqlQuery -ConnectionId $connId -Query "SELECT * FROM users WHERE age > @age" -Parameters @{age = 18}
#>
function Invoke-MySqlQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConnectionId,
        
        [Parameter(Mandatory = $true)]
        [string]$Query,
        
        [Parameter()]
        [hashtable]$Parameters = @{},
        
        [Parameter()]
        [int]$CommandTimeout = 30
    )
    
    if (-not $script:MySqlConnections.ContainsKey($ConnectionId)) {
        Write-Error "Connection ID '$ConnectionId' not found"
        return
    }
    
    $connection = $script:MySqlConnections[$ConnectionId]
    
    if ($connection.State -ne 'Open') {
        Write-Error "Connection '$ConnectionId' is not open"
        return
    }
    
    try {
        $command = $connection.CreateCommand()
        $command.CommandText = $Query
        $command.CommandTimeout = $CommandTimeout
        
        # Add parameters
        foreach ($param in $Parameters.GetEnumerator()) {
            $null = $command.Parameters.AddWithValue("@$($param.Key)", $param.Value)
        }
        
        $reader = $command.ExecuteReader()
        $results = @()
        
        while ($reader.Read()) {
            $row = @{}
            for ($i = 0; $i -lt $reader.FieldCount; $i++) {
                $columnName = $reader.GetName($i)
                $row[$columnName] = if ($reader.IsDBNull($i)) { $null } else { $reader.GetValue($i) }
            }
            $results += [PSCustomObject]$row
        }
        
        $reader.Close()
        $command.Dispose()
        
        return $results
    }
    catch {
        Write-Error "Failed to execute query: $($_.Exception.Message)"
        return $null
    }
}

<#
.SYNOPSIS
    Executes a non-query SQL statement against a MySQL database.

.DESCRIPTION
    Executes INSERT, UPDATE, DELETE, or other non-query SQL statements.

.PARAMETER ConnectionId
    The connection identifier returned by Connect-MySqlDatabase.

.PARAMETER Query
    The SQL statement to execute.

.PARAMETER Parameters
    Optional hashtable of parameters for parameterized queries.

.PARAMETER CommandTimeout
    Command timeout in seconds (default: 30).

.EXAMPLE
    $rowsAffected = Invoke-MySqlNonQuery -ConnectionId $connId -Query "UPDATE users SET name = @name WHERE id = @id" -Parameters @{name = "John"; id = 1}
#>
function Invoke-MySqlNonQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConnectionId,
        
        [Parameter(Mandatory = $true)]
        [string]$Query,
        
        [Parameter()]
        [hashtable]$Parameters = @{},
        
        [Parameter()]
        [int]$CommandTimeout = 30
    )
    
    if (-not $script:MySqlConnections.ContainsKey($ConnectionId)) {
        Write-Error "Connection ID '$ConnectionId' not found"
        return -1
    }
    
    $connection = $script:MySqlConnections[$ConnectionId]
    
    if ($connection.State -ne 'Open') {
        Write-Error "Connection '$ConnectionId' is not open"
        return -1
    }
    
    try {
        $command = $connection.CreateCommand()
        $command.CommandText = $Query
        $command.CommandTimeout = $CommandTimeout
        
        # Add parameters
        foreach ($param in $Parameters.GetEnumerator()) {
            $null = $command.Parameters.AddWithValue("@$($param.Key)", $param.Value)
        }
        
        $rowsAffected = $command.ExecuteNonQuery()
        $command.Dispose()
        
        Write-Verbose "Query executed successfully. Rows affected: $rowsAffected"
        return $rowsAffected
    }
    catch {
        Write-Error "Failed to execute non-query: $($_.Exception.Message)"
        return -1
    }
}

<#
.SYNOPSIS
    Tests a MySQL database connection.

.DESCRIPTION
    Tests if the specified connection is still active and responsive.

.PARAMETER ConnectionId
    The connection identifier returned by Connect-MySqlDatabase.

.EXAMPLE
    $isConnected = Test-MySqlConnection -ConnectionId $connId
#>
function Test-MySqlConnection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConnectionId
    )
    
    if (-not $script:MySqlConnections.ContainsKey($ConnectionId)) {
        return $false
    }
    
    $connection = $script:MySqlConnections[$ConnectionId]
    
    try {
        if ($connection.State -eq 'Open') {
            # Execute a simple query to test the connection
            $command = $connection.CreateCommand()
            $command.CommandText = "SELECT 1"
            $command.CommandTimeout = 5
            $null = $command.ExecuteScalar()
            $command.Dispose()
            return $true
        }
        return $false
    }
    catch {
        Write-Verbose "Connection test failed: $($_.Exception.Message)"
        return $false
    }
}

<#
.SYNOPSIS
    Gets information about a MySQL database connection.

.DESCRIPTION
    Returns information about the specified connection including server version, database name, and connection state.

.PARAMETER ConnectionId
    The connection identifier returned by Connect-MySqlDatabase.

.EXAMPLE
    $info = Get-MySqlConnectionInfo -ConnectionId $connId
#>
function Get-MySqlConnectionInfo {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConnectionId
    )
    
    if (-not $script:MySqlConnections.ContainsKey($ConnectionId)) {
        Write-Error "Connection ID '$ConnectionId' not found"
        return $null
    }
    
    $connection = $script:MySqlConnections[$ConnectionId]
    
    return [PSCustomObject]@{
        ConnectionId = $ConnectionId
        State = $connection.State
        Database = $connection.Database
        DataSource = $connection.DataSource
        ServerVersion = if ($connection.State -eq 'Open') { $connection.ServerVersion } else { 'N/A' }
        ConnectionTimeout = $connection.ConnectionTimeout
    }
}

<#
.SYNOPSIS
    Executes multiple SQL statements within a transaction.

.DESCRIPTION
    Executes a series of SQL statements within a database transaction. If any statement fails, the entire transaction is rolled back.

.PARAMETER ConnectionId
    The connection identifier returned by Connect-MySqlDatabase.

.PARAMETER Queries
    Array of SQL statements to execute within the transaction.

.PARAMETER Parameters
    Optional array of hashtables containing parameters for each query.

.PARAMETER CommandTimeout
    Command timeout in seconds for each statement (default: 30).

.EXAMPLE
    $queries = @("INSERT INTO users (name) VALUES (@name)", "UPDATE users SET active = 1 WHERE name = @name")
    $params = @(@{name = "John"}, @{name = "John"})
    $success = Invoke-MySqlTransaction -ConnectionId $connId -Queries $queries -Parameters $params
#>
function Invoke-MySqlTransaction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConnectionId,
        
        [Parameter(Mandatory = $true)]
        [string[]]$Queries,
        
        [Parameter()]
        [hashtable[]]$Parameters = @(),
        
        [Parameter()]
        [int]$CommandTimeout = 30
    )
    
    if (-not $script:MySqlConnections.ContainsKey($ConnectionId)) {
        Write-Error "Connection ID '$ConnectionId' not found"
        return $false
    }
    
    $connection = $script:MySqlConnections[$ConnectionId]
    
    if ($connection.State -ne 'Open') {
        Write-Error "Connection '$ConnectionId' is not open"
        return $false
    }
    
    $transaction = $null
    try {
        $transaction = $connection.BeginTransaction()
        
        for ($i = 0; $i -lt $Queries.Count; $i++) {
            $command = $connection.CreateCommand()
            $command.Transaction = $transaction
            $command.CommandText = $Queries[$i]
            $command.CommandTimeout = $CommandTimeout
            
            # Add parameters if provided
            if ($i -lt $Parameters.Count -and $Parameters[$i]) {
                foreach ($param in $Parameters[$i].GetEnumerator()) {
                    $null = $command.Parameters.AddWithValue("@$($param.Key)", $param.Value)
                }
            }
            
            $null = $command.ExecuteNonQuery()
            $command.Dispose()
        }
        
        $transaction.Commit()
        Write-Verbose "Transaction completed successfully"
        return $true
    }
    catch {
        if ($transaction) {
            try {
                $transaction.Rollback()
                Write-Verbose "Transaction rolled back due to error"
            }
            catch {
                Write-Warning "Failed to rollback transaction: $($_.Exception.Message)"
            }
        }
        Write-Error "Transaction failed: $($_.Exception.Message)"
        return $false
    }
    finally {
        if ($transaction) {
            $transaction.Dispose()
        }
    }
}

<#
.SYNOPSIS
    Gets a list of tables in the MySQL database.

.DESCRIPTION
    Returns information about tables in the specified database.

.PARAMETER ConnectionId
    The connection identifier returned by Connect-MySqlDatabase.

.PARAMETER DatabaseName
    Optional database name. If not specified, uses the current database.

.EXAMPLE
    $tables = Get-MySqlTables -ConnectionId $connId
#>
function Get-MySqlTables {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConnectionId,
        
        [Parameter()]
        [string]$DatabaseName
    )
    
    $query = if ($DatabaseName) {
        "SELECT TABLE_NAME, TABLE_TYPE, ENGINE, TABLE_ROWS, DATA_LENGTH, INDEX_LENGTH 
         FROM information_schema.TABLES 
         WHERE TABLE_SCHEMA = @database
         ORDER BY TABLE_NAME"
    } else {
        "SELECT TABLE_NAME, TABLE_TYPE, ENGINE, TABLE_ROWS, DATA_LENGTH, INDEX_LENGTH 
         FROM information_schema.TABLES 
         WHERE TABLE_SCHEMA = DATABASE()
         ORDER BY TABLE_NAME"
    }
    
    $parameters = if ($DatabaseName) { @{database = $DatabaseName} } else { @{} }
    
    return Invoke-MySqlQuery -ConnectionId $ConnectionId -Query $query -Parameters $parameters
}

<#
.SYNOPSIS
    Gets the schema information for a MySQL table.

.DESCRIPTION
    Returns detailed column information for the specified table.

.PARAMETER ConnectionId
    The connection identifier returned by Connect-MySqlDatabase.

.PARAMETER TableName
    Name of the table to get schema information for.

.PARAMETER DatabaseName
    Optional database name. If not specified, uses the current database.

.EXAMPLE
    $schema = Get-MySqlTableSchema -ConnectionId $connId -TableName "users"
#>
function Get-MySqlTableSchema {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConnectionId,
        
        [Parameter(Mandatory = $true)]
        [string]$TableName,
        
        [Parameter()]
        [string]$DatabaseName
    )
    
    $query = if ($DatabaseName) {
        "SELECT COLUMN_NAME, DATA_TYPE, IS_NULLABLE, COLUMN_DEFAULT, COLUMN_KEY, EXTRA, COLUMN_COMMENT
         FROM information_schema.COLUMNS 
         WHERE TABLE_SCHEMA = @database AND TABLE_NAME = @table
         ORDER BY ORDINAL_POSITION"
    } else {
        "SELECT COLUMN_NAME, DATA_TYPE, IS_NULLABLE, COLUMN_DEFAULT, COLUMN_KEY, EXTRA, COLUMN_COMMENT
         FROM information_schema.COLUMNS 
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = @table
         ORDER BY ORDINAL_POSITION"
    }
    
    $parameters = if ($DatabaseName) { @{database = $DatabaseName; table = $TableName} } else { @{table = $TableName} }
    
    return Invoke-MySqlQuery -ConnectionId $ConnectionId -Query $query -Parameters $parameters
}

<#
.SYNOPSIS
    Executes a SELECT query with automatic connection management.

.DESCRIPTION
    Creates a connection, executes a SELECT query, and automatically disposes the connection.
    This is equivalent to C#'s 'using' statement pattern for connection management.

.PARAMETER ConnectionString
    Complete MySQL connection string.

.PARAMETER Server
    MySQL server hostname or IP address.

.PARAMETER Database
    Database name to connect to.

.PARAMETER UserId
    Username for authentication.

.PARAMETER Password
    Password for authentication (use SecureString for security).

.PARAMETER Port
    MySQL server port (default: 3306).

.PARAMETER Query
    The SQL SELECT query to execute.

.PARAMETER Parameters
    Optional hashtable of parameters for parameterized queries.

.PARAMETER CommandTimeout
    Command timeout in seconds (default: 30).

.PARAMETER ConnectionTimeout
    Connection timeout in seconds (default: 30).

.EXAMPLE
    $results = Use-MySqlQuery -Server "localhost" -Database "testdb" -UserId "user" -Password $securePassword -Query "SELECT * FROM users WHERE age > @age" -Parameters @{age = 18}

.EXAMPLE
    $results = Use-MySqlQuery -ConnectionString "Server=localhost;Database=testdb;Uid=user;Pwd=password;" -Query "SELECT COUNT(*) as user_count FROM users"
#>
function Use-MySqlQuery {
    [CmdletBinding(DefaultParameterSetName = 'Parameters')]
    param(
        [Parameter(Mandatory = $true, ParameterSetName = 'ConnectionString')]
        [string]$ConnectionString,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Server,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Database,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$UserId,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [SecureString]$Password,
        
        [Parameter(ParameterSetName = 'Parameters')]
        [int]$Port = 3306,
        
        [Parameter(Mandatory = $true)]
        [string]$Query,
        
        [Parameter()]
        [hashtable]$Parameters = @{},
        
        [Parameter()]
        [int]$CommandTimeout = 30,
        
        [Parameter()]
        [int]$ConnectionTimeout = 30
    )
    
    $connectionId = $null
    try {
        # Create connection parameters
        if ($PSCmdlet.ParameterSetName -eq 'Parameters') {
            $connectionId = Connect-MySqlDatabase -Server $Server -Database $Database -UserId $UserId -Password $Password -Port $Port -ConnectionTimeout $ConnectionTimeout
        } else {
            $connectionId = Connect-MySqlDatabase -ConnectionString $ConnectionString -ConnectionTimeout $ConnectionTimeout
        }
        
        if (-not $connectionId) {
            throw "Failed to establish database connection"
        }
        
        # Execute query
        return Invoke-MySqlQuery -ConnectionId $connectionId -Query $Query -Parameters $Parameters -CommandTimeout $CommandTimeout
    }
    finally {
        # Always cleanup connection
        if ($connectionId) {
            Disconnect-MySqlDatabase -ConnectionId $connectionId
        }
    }
}

<#
.SYNOPSIS
    Executes a non-query SQL statement with automatic connection management.

.DESCRIPTION
    Creates a connection, executes INSERT/UPDATE/DELETE/DDL statements, and automatically disposes the connection.
    This is equivalent to C#'s 'using' statement pattern for connection management.

.PARAMETER ConnectionString
    Complete MySQL connection string.

.PARAMETER Server
    MySQL server hostname or IP address.

.PARAMETER Database
    Database name to connect to.

.PARAMETER UserId
    Username for authentication.

.PARAMETER Password
    Password for authentication (use SecureString for security).

.PARAMETER Port
    MySQL server port (default: 3306).

.PARAMETER Query
    The SQL statement to execute.

.PARAMETER Parameters
    Optional hashtable of parameters for parameterized queries.

.PARAMETER CommandTimeout
    Command timeout in seconds (default: 30).

.PARAMETER ConnectionTimeout
    Connection timeout in seconds (default: 30).

.EXAMPLE
    $rowsAffected = Use-MySqlNonQuery -Server "localhost" -Database "testdb" -UserId "user" -Password $securePassword -Query "INSERT INTO users (name, email) VALUES (@name, @email)" -Parameters @{name = "John"; email = "john@example.com"}

.EXAMPLE
    $rowsAffected = Use-MySqlNonQuery -ConnectionString "Server=localhost;Database=testdb;Uid=user;Pwd=password;" -Query "UPDATE users SET active = 1 WHERE last_login < @cutoff" -Parameters @{cutoff = (Get-Date).AddDays(-30)}
#>
function Use-MySqlNonQuery {
    [CmdletBinding(DefaultParameterSetName = 'Parameters')]
    param(
        [Parameter(Mandatory = $true, ParameterSetName = 'ConnectionString')]
        [string]$ConnectionString,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Server,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Database,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$UserId,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [SecureString]$Password,
        
        [Parameter(ParameterSetName = 'Parameters')]
        [int]$Port = 3306,
        
        [Parameter(Mandatory = $true)]
        [string]$Query,
        
        [Parameter()]
        [hashtable]$Parameters = @{},
        
        [Parameter()]
        [int]$CommandTimeout = 30,
        
        [Parameter()]
        [int]$ConnectionTimeout = 30
    )
    
    $connectionId = $null
    try {
        # Create connection parameters
        if ($PSCmdlet.ParameterSetName -eq 'Parameters') {
            $connectionId = Connect-MySqlDatabase -Server $Server -Database $Database -UserId $UserId -Password $Password -Port $Port -ConnectionTimeout $ConnectionTimeout
        } else {
            $connectionId = Connect-MySqlDatabase -ConnectionString $ConnectionString -ConnectionTimeout $ConnectionTimeout
        }
        
        if (-not $connectionId) {
            throw "Failed to establish database connection"
        }
        
        # Execute non-query
        return Invoke-MySqlNonQuery -ConnectionId $connectionId -Query $Query -Parameters $Parameters -CommandTimeout $CommandTimeout
    }
    finally {
        # Always cleanup connection
        if ($connectionId) {
            Disconnect-MySqlDatabase -ConnectionId $connectionId
        }
    }
}

<#
.SYNOPSIS
    Executes multiple SQL statements within a transaction with automatic connection management.

.DESCRIPTION
    Creates a connection, executes multiple statements within a transaction, and automatically disposes the connection.
    If any statement fails, the entire transaction is rolled back.

.PARAMETER ConnectionString
    Complete MySQL connection string.

.PARAMETER Server
    MySQL server hostname or IP address.

.PARAMETER Database
    Database name to connect to.

.PARAMETER UserId
    Username for authentication.

.PARAMETER Password
    Password for authentication (use SecureString for security).

.PARAMETER Port
    MySQL server port (default: 3306).

.PARAMETER Queries
    Array of SQL statements to execute within the transaction.

.PARAMETER Parameters
    Optional array of hashtables containing parameters for each query.

.PARAMETER CommandTimeout
    Command timeout in seconds for each statement (default: 30).

.PARAMETER ConnectionTimeout
    Connection timeout in seconds (default: 30).

.EXAMPLE
    $queries = @("INSERT INTO users (name) VALUES (@name)", "UPDATE statistics SET user_count = user_count + 1")
    $params = @(@{name = "John"}, @{})
    $success = Use-MySqlTransaction -Server "localhost" -Database "testdb" -UserId "user" -Password $securePassword -Queries $queries -Parameters $params
#>
function Use-MySqlTransaction {
    [CmdletBinding(DefaultParameterSetName = 'Parameters')]
    param(
        [Parameter(Mandatory = $true, ParameterSetName = 'ConnectionString')]
        [string]$ConnectionString,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Server,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Database,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$UserId,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [SecureString]$Password,
        
        [Parameter(ParameterSetName = 'Parameters')]
        [int]$Port = 3306,
        
        [Parameter(Mandatory = $true)]
        [string[]]$Queries,
        
        [Parameter()]
        [hashtable[]]$Parameters = @(),
        
        [Parameter()]
        [int]$CommandTimeout = 30,
        
        [Parameter()]
        [int]$ConnectionTimeout = 30
    )
    
    $connectionId = $null
    try {
        # Create connection parameters
        if ($PSCmdlet.ParameterSetName -eq 'Parameters') {
            $connectionId = Connect-MySqlDatabase -Server $Server -Database $Database -UserId $UserId -Password $Password -Port $Port -ConnectionTimeout $ConnectionTimeout
        } else {
            $connectionId = Connect-MySqlDatabase -ConnectionString $ConnectionString -ConnectionTimeout $ConnectionTimeout
        }
        
        if (-not $connectionId) {
            throw "Failed to establish database connection"
        }
        
        # Execute transaction
        return Invoke-MySqlTransaction -ConnectionId $connectionId -Queries $Queries -Parameters $Parameters -CommandTimeout $CommandTimeout
    }
    finally {
        # Always cleanup connection
        if ($connectionId) {
            Disconnect-MySqlDatabase -ConnectionId $connectionId
        }
    }
}

<#
.SYNOPSIS
    Executes a script block with an automatically managed MySQL connection.

.DESCRIPTION
    Creates a MySQL connection, passes it to a script block for execution, and automatically disposes the connection.
    This provides the most flexible "using" pattern equivalent for PowerShell.

.PARAMETER ConnectionString
    Complete MySQL connection string.

.PARAMETER Server
    MySQL server hostname or IP address.

.PARAMETER Database
    Database name to connect to.

.PARAMETER UserId
    Username for authentication.

.PARAMETER Password
    Password for authentication (use SecureString for security).

.PARAMETER Port
    MySQL server port (default: 3306).

.PARAMETER ScriptBlock
    Script block to execute with the connection. The connection ID is passed as the first parameter.

.PARAMETER ConnectionTimeout
    Connection timeout in seconds (default: 30).

.EXAMPLE
    $results = Use-MySqlConnection -Server "localhost" -Database "testdb" -UserId "user" -Password $securePassword -ScriptBlock {
        param($connectionId)
        
        # Execute multiple operations
        $users = Invoke-MySqlQuery -ConnectionId $connectionId -Query "SELECT * FROM users"
        $count = Invoke-MySqlQuery -ConnectionId $connectionId -Query "SELECT COUNT(*) as total FROM orders"
        
        return @{
            Users = $users
            OrderCount = $count
        }
    }
#>
function Use-MySqlConnection {
    [CmdletBinding(DefaultParameterSetName = 'Parameters')]
    param(
        [Parameter(Mandatory = $true, ParameterSetName = 'ConnectionString')]
        [string]$ConnectionString,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Server,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$Database,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [string]$UserId,
        
        [Parameter(Mandatory = $true, ParameterSetName = 'Parameters')]
        [SecureString]$Password,
        
        [Parameter(ParameterSetName = 'Parameters')]
        [int]$Port = 3306,
        
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,
        
        [Parameter()]
        [int]$ConnectionTimeout = 30
    )
    
    $connectionId = $null
    try {
        # Create connection parameters
        if ($PSCmdlet.ParameterSetName -eq 'Parameters') {
            $connectionId = Connect-MySqlDatabase -Server $Server -Database $Database -UserId $UserId -Password $Password -Port $Port -ConnectionTimeout $ConnectionTimeout
        } else {
            $connectionId = Connect-MySqlDatabase -ConnectionString $ConnectionString -ConnectionTimeout $ConnectionTimeout
        }
        
        if (-not $connectionId) {
            throw "Failed to establish database connection"
        }
        
        # Execute script block with connection ID
        return & $ScriptBlock $connectionId
    }
    finally {
        # Always cleanup connection
        if ($connectionId) {
            Disconnect-MySqlDatabase -ConnectionId $connectionId
        }
    }
}

# Export functions
Export-ModuleMember -Function @(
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
