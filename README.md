# MySqlConnector PowerShell Module

A comprehensive PowerShell module for MySQL database connectivity using the MySqlConnector .NET library. This module provides a set of PowerShell functions for database operations with proper connection management and automatic cleanup.

## Features

- **Secure Connection Management**: Connections are tracked and automatically cleaned up
- **Multiple Connection Support**: Maintain multiple database connections simultaneously
- **"Using" Pattern Functions**: Automatic connection lifecycle management (like C#'s `using` statement)
- **Parameterized Queries**: Built-in support for safe parameterized SQL queries
- **Transaction Support**: Execute multiple operations within database transactions
- **Connection Testing**: Test connection health and validity
- **Schema Information**: Retrieve database and table schema information
- **Comprehensive Error Handling**: Proper error handling and reporting
- **Memory Management**: Automatic cleanup of resources and connections

## Installation

1. Ensure you have the MySqlConnector DLLs in your module directory
2. Import the module:
   ```powershell
   Import-Module .\MySqlConnectorModule.psd1
   ```

## Functions

The module provides two types of functions:

1. **Manual Connection Management Functions**: Traditional functions where you explicitly connect and disconnect
2. **Automatic Connection Management Functions**: "Using-style" functions that handle connection lifecycle automatically

### Automatic Connection Management Functions (Recommended)

These functions automatically handle connection creation and cleanup, similar to C#'s `using` statement pattern.

#### `Use-MySqlQuery`
Executes a SELECT query with automatic connection management.

**Parameters:**
- `ConnectionString`: Complete MySQL connection string, OR
- `Server`, `Database`, `UserId`, `Password`, `Port`: Individual connection parameters
- `Query`: The SQL SELECT query to execute
- `Parameters`: Optional hashtable of parameters for parameterized queries
- `CommandTimeout`: Command timeout in seconds (default: 30)
- `ConnectionTimeout`: Connection timeout in seconds (default: 30)

**Examples:**
```powershell
# Using individual parameters
$results = Use-MySqlQuery -Server "localhost" -Database "testdb" -UserId "user" -Password $securePassword -Query "SELECT * FROM users WHERE age > @age" -Parameters @{age = 18}

# Using connection string
$results = Use-MySqlQuery -ConnectionString "Server=localhost;Database=testdb;Uid=user;Pwd=password;" -Query "SELECT COUNT(*) as user_count FROM users"
```

#### `Use-MySqlNonQuery`
Executes INSERT, UPDATE, DELETE, or DDL statements with automatic connection management.

**Parameters:**
- Same connection parameters as `Use-MySqlQuery`
- `Query`: The SQL statement to execute
- `Parameters`: Optional hashtable of parameters

**Examples:**
```powershell
# Insert with automatic connection management
$rowsAffected = Use-MySqlNonQuery -Server "localhost" -Database "testdb" -UserId "user" -Password $securePassword -Query "INSERT INTO users (name, email) VALUES (@name, @email)" -Parameters @{name = "John"; email = "john@example.com"}

# Update with connection string
$rowsAffected = Use-MySqlNonQuery -ConnectionString $connString -Query "UPDATE users SET active = 1 WHERE last_login < @cutoff" -Parameters @{cutoff = (Get-Date).AddDays(-30)}
```

#### `Use-MySqlTransaction`
Executes multiple SQL statements within a transaction with automatic connection management.

**Parameters:**
- Same connection parameters as above
- `Queries`: Array of SQL statements to execute within the transaction
- `Parameters`: Optional array of hashtables containing parameters for each query

**Examples:**
```powershell
$queries = @("INSERT INTO users (name) VALUES (@name)", "UPDATE statistics SET user_count = user_count + 1")
$params = @(@{name = "John"}, @{})
$success = Use-MySqlTransaction -Server "localhost" -Database "testdb" -UserId "user" -Password $securePassword -Queries $queries -Parameters $params
```

#### `Use-MySqlConnection`
Executes a script block with an automatically managed MySQL connection (most flexible option).

**Parameters:**
- Same connection parameters as above
- `ScriptBlock`: Script block to execute with the connection (connection ID is passed as parameter)

**Examples:**
```powershell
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
```

### Manual Connection Management Functions

Use these functions when you need to maintain a connection across multiple operations or have specific connection management requirements.

#### `Connect-MySqlDatabase`
Establishes a connection to a MySQL database.

**Parameters:**
- `ConnectionString`: Complete MySQL connection string
- `Server`: MySQL server hostname/IP
- `Database`: Database name
- `UserId`: Username for authentication
- `Password`: SecureString password
- `Port`: MySQL port (default: 3306)
- `ConnectionTimeout`: Connection timeout in seconds (default: 30)
- `ConnectionId`: Custom connection identifier (optional)

**Examples:**
```powershell
# Using individual parameters
$connId = Connect-MySqlDatabase -Server "localhost" -Database "testdb" -UserId "user" -Password (ConvertTo-SecureString "password" -AsPlainText -Force)

# Using connection string
$connId = Connect-MySqlDatabase -ConnectionString "Server=localhost;Database=testdb;Uid=user;Pwd=password;"

# With custom connection ID
$connId = Connect-MySqlDatabase -Server "localhost" -Database "testdb" -UserId "user" -Password $securePassword -ConnectionId "MyConnection"
```

#### `Disconnect-MySqlDatabase`
Closes and disposes of a MySQL database connection.

```powershell
Disconnect-MySqlDatabase -ConnectionId $connId
```

#### `Test-MySqlConnection`
Tests if a connection is still active and responsive.

```powershell
$isConnected = Test-MySqlConnection -ConnectionId $connId
```

#### `Get-MySqlConnectionInfo`
Returns information about a database connection.

```powershell
$info = Get-MySqlConnectionInfo -ConnectionId $connId
```

### Query Operations

#### `Invoke-MySqlQuery`
Executes SELECT queries and returns results as PowerShell objects.

**Parameters:**
- `ConnectionId`: Connection identifier
- `Query`: SQL SELECT query
- `Parameters`: Hashtable of parameters (optional)
- `CommandTimeout`: Command timeout in seconds (default: 30)

```powershell
# Simple query
$results = Invoke-MySqlQuery -ConnectionId $connId -Query "SELECT * FROM users"

# Parameterized query
$results = Invoke-MySqlQuery -ConnectionId $connId -Query "SELECT * FROM users WHERE age > @age" -Parameters @{age = 18}
```

#### `Invoke-MySqlNonQuery`
Executes INSERT, UPDATE, DELETE, or other non-query statements.

```powershell
# Insert with parameters
$rowsAffected = Invoke-MySqlNonQuery -ConnectionId $connId -Query "INSERT INTO users (name, email) VALUES (@name, @email)" -Parameters @{name = "John"; email = "john@example.com"}

# Update
$rowsAffected = Invoke-MySqlNonQuery -ConnectionId $connId -Query "UPDATE users SET active = 1 WHERE id = @id" -Parameters @{id = 1}
```

### Transaction Support

#### `Invoke-MySqlTransaction`
Executes multiple SQL statements within a transaction.

```powershell
$queries = @(
    "INSERT INTO users (name) VALUES (@name)",
    "UPDATE statistics SET user_count = user_count + 1"
)
$params = @(
    @{name = "John"},
    @{}
)
$success = Invoke-MySqlTransaction -ConnectionId $connId -Queries $queries -Parameters $params
```

### Schema Information

#### `Get-MySqlTables`
Returns information about tables in the database.

```powershell
$tables = Get-MySqlTables -ConnectionId $connId
$tables = Get-MySqlTables -ConnectionId $connId -DatabaseName "specificdb"
```

#### `Get-MySqlTableSchema`
Returns detailed column information for a table.

```powershell
$schema = Get-MySqlTableSchema -ConnectionId $connId -TableName "users"
$schema = Get-MySqlTableSchema -ConnectionId $connId -TableName "users" -DatabaseName "specificdb"
```

## Function Comparison: Manual vs Automatic

### Manual Connection Management (Traditional)
```powershell
# You manage the connection lifecycle
$connId = Connect-MySqlDatabase -Server "localhost" -Database "mydb" -UserId "user" -Password $securePassword
try {
    $results = Invoke-MySqlQuery -ConnectionId $connId -Query "SELECT * FROM users"
    $rowsAffected = Invoke-MySqlNonQuery -ConnectionId $connId -Query "UPDATE users SET active = 1"
}
finally {
    Disconnect-MySqlDatabase -ConnectionId $connId
}
```

### Automatic Connection Management (Recommended)
```powershell
# Connection is automatically managed
$results = Use-MySqlQuery -Server "localhost" -Database "mydb" -UserId "user" -Password $securePassword -Query "SELECT * FROM users"
$rowsAffected = Use-MySqlNonQuery -Server "localhost" -Database "mydb" -UserId "user" -Password $securePassword -Query "UPDATE users SET active = 1"
```

### When to Use Which Approach

**Use Automatic Functions When:**
- Performing single operations
- You want the simplest, safest code
- You want guaranteed connection cleanup
- Equivalent to C#'s `using` statement pattern

**Use Manual Functions When:**
- You need to perform multiple related operations on the same connection
- You want to minimize connection overhead for multiple operations
- You need fine-grained control over connection timing
- Working with transactions that span multiple function calls

## Connection Management Features

### Automatic Cleanup
- Connections are automatically cleaned up when the module is removed
- All open connections are properly closed and disposed
- Memory is freed appropriately

### Multiple Connections
```powershell
$conn1 = Connect-MySqlDatabase -Server "server1" -Database "db1" -UserId "user1" -Password $pass1 -ConnectionId "Connection1"
$conn2 = Connect-MySqlDatabase -Server "server2" -Database "db2" -UserId "user2" -Password $pass2 -ConnectionId "Connection2"

# Use different connections for different operations
$results1 = Invoke-MySqlQuery -ConnectionId $conn1 -Query "SELECT * FROM table1"
$results2 = Invoke-MySqlQuery -ConnectionId $conn2 -Query "SELECT * FROM table2"
```

### Security Features
- Passwords are handled as SecureString objects
- Parameterized queries prevent SQL injection
- Connection strings are not logged in verbose output
- Memory is cleared after password usage

## Error Handling

The module includes comprehensive error handling:
- Connection failures are properly reported
- SQL errors include detailed exception information
- Transactions are automatically rolled back on errors
- Resources are cleaned up even when errors occur

## Best Practices

1. **Always use parameterized queries** to prevent SQL injection
2. **Use SecureString for passwords** to enhance security
3. **Test connections** before performing operations
4. **Use transactions** for related operations that should succeed or fail together
5. **Properly disconnect** when done (or rely on automatic cleanup)
6. **Handle errors appropriately** in your scripts

## Example Usage

### Quick Start with Automatic Connection Management (Recommended)

```powershell
# Import module
Import-Module .\MySqlConnectorModule.psd1

# Simple query - connection automatically managed
$users = Use-MySqlQuery -Server "localhost" -Database "mydb" -UserId "myuser" -Password (ConvertTo-SecureString "mypassword" -AsPlainText -Force) -Query "SELECT * FROM users WHERE active = @active" -Parameters @{active = 1}

# Display results
$users | Format-Table -AutoSize

# Insert new user - connection automatically managed
$rowsInserted = Use-MySqlNonQuery -Server "localhost" -Database "mydb" -UserId "myuser" -Password (ConvertTo-SecureString "mypassword" -AsPlainText -Force) -Query "INSERT INTO users (name, email) VALUES (@name, @email)" -Parameters @{
    name = "New User"
    email = "newuser@example.com"
}

Write-Host "Inserted $rowsInserted row(s)"
```

### Advanced Usage with Script Block

```powershell
# Complex operations with automatic connection management
$results = Use-MySqlConnection -Server "localhost" -Database "mydb" -UserId "myuser" -Password (ConvertTo-SecureString "mypassword" -AsPlainText -Force) -ScriptBlock {
    param($connectionId)
    
    # Multiple operations within the same connection
    $userCount = Invoke-MySqlQuery -ConnectionId $connectionId -Query "SELECT COUNT(*) as total FROM users"
    $recentUsers = Invoke-MySqlQuery -ConnectionId $connectionId -Query "SELECT * FROM users WHERE created_at > @since" -Parameters @{since = (Get-Date).AddDays(-7)}
    
    return @{
        TotalUsers = $userCount[0].total
        RecentUsers = $recentUsers
    }
}
```

### Traditional Manual Connection Management

```powershell
# Import module
Import-Module .\MySqlConnectorModule.psd1

# Connect
$connId = Connect-MySqlDatabase -Server "localhost" -Database "mydb" -UserId "myuser" -Password (ConvertTo-SecureString "mypassword" -AsPlainText -Force)

if ($connId) {
    try {
        # Query data
        $users = Invoke-MySqlQuery -ConnectionId $connId -Query "SELECT * FROM users WHERE active = @active" -Parameters @{active = 1}
        
        # Display results
        $users | Format-Table -AutoSize
        
        # Insert new user
        $rowsInserted = Invoke-MySqlNonQuery -ConnectionId $connId -Query "INSERT INTO users (name, email) VALUES (@name, @email)" -Parameters @{
            name = "New User"
            email = "newuser@example.com"
        }
        
        Write-Host "Inserted $rowsInserted row(s)"
    }
    finally {
        # Always disconnect
        Disconnect-MySqlDatabase -ConnectionId $connId
    }
}
```

## Complete Function List

### Automatic Connection Management Functions (Recommended)
- `Use-MySqlQuery` - Execute SELECT queries with auto-cleanup
- `Use-MySqlNonQuery` - Execute INSERT/UPDATE/DELETE with auto-cleanup  
- `Use-MySqlTransaction` - Execute transactions with auto-cleanup
- `Use-MySqlConnection` - Execute script block with managed connection

### Manual Connection Management Functions
- `Connect-MySqlDatabase` - Establish database connection
- `Disconnect-MySqlDatabase` - Close database connection
- `Invoke-MySqlQuery` - Execute SELECT queries
- `Invoke-MySqlNonQuery` - Execute INSERT/UPDATE/DELETE
- `Invoke-MySqlTransaction` - Execute transactions
- `Test-MySqlConnection` - Test connection health
- `Get-MySqlConnectionInfo` - Get connection information
- `Get-MySqlTables` - List database tables
- `Get-MySqlTableSchema` - Get table schema information

## Requirements

- PowerShell 5.1 or later
- MySqlConnector .NET standard 2.0 library and dependencies
- MySQL server access

## Dependencies

The module automatically loads the following assemblies:
- MySqlConnector.dll
- System.Buffers.dll
- System.Memory.dll
- System.Numerics.Vectors.dll
- System.Runtime.CompilerServices.Unsafe.dll
- System.Threading.Tasks.Extensions.dll
- Microsoft.Bcl.AsyncInterfaces.dll
- System.Diagnostics.DiagnosticSource.dll
