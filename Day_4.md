# Day 4

## Intro to JDBC

**Learning Objectives**

After completing this module, associates should be able to:

- Describe JDBC and its uses.
- Successfully get started with using JDBC.

**Description**

JDBC stands for Java Database Connectivity. It is a relatively low-level API used to write Java code that interacts with relational databases via SQL.

### Steps for Using JDBC

To interact with a database, we need to do several things:

- Obtain a JDBC driver.
- Open a connection using:
  - Database URL.
  - Username.
  - Password.
- Execute an SQL statement using either:
  - `Statement`.
  - `PreparedStatement`.
  - `CallableStatement`.
- Retrieve the results of executing the statement.
- Close the connection.

#### Database JDBC Drivers

Because JDBC is a Java language API, it is database agnostic. It uses database drivers which implement the interfaces defined in the JDBC API for the given database. Many JDBC drivers are available through Maven's central repository and can be added as a dependency in the `pom.xml` file.

#### Creating a Connection

Now we can use the `DriverManager` class to get a `Connection` to the database, given that we have the JDBC URL, username, and password. Generally, these parameters should be stored in an external configuration file that can be loaded dynamically and changed without affecting the application code.

```
try (Connection conn = DriverManager.getConnection(DB_URL, USERNAME, PASSWORD)) {
  // More code goes here
} catch (SQLException e) {}
```

Alternatively, the `DataSource` interface could be used to make connections and is covered extensively in this [Oracle tutorial](https://docs.oracle.com/javase/tutorial/jdbc/basics/sqldatasources.html).

It's always a good idea to close your resources; here we've used the `try-with-resources` syntax to automatically close the `Connection` being created after the block ends.

##### Autocommit Mode

By default, when a connection is created, it is in auto-commit mode, so every SQL statement acts as a transaction and is committed immediately after execution. To manually group statements into a transaction, simply call:

```
Connection conn = DriverManager.getConnection(DB_URL, USERNAME, PASSWORD);
conn.setAutoCommit(false);
// Execute some SQL statements...
conn.commit();
```

##### JDBC String

The database URL is an address pointing to the database to be used, also known as the JDBC String. The format of this URL varies between database vendors, as shown in the table below:

| RDBMS | JDBC driver | URL format |
| --- | --- | --- |
| MySQL | `com.mysql.jdbc.Driver` | jdbc:mysql://hostname/databaseName |
| Oracle | `oracle.jdbc.driver.OracleDriver` | jdbc:oracle:thin:@hostname:portNumber:databaseName |
| SQLServer | `com.microsoft.sqlserver.jdbc.SQLServerDriver` | jdbc:sqlserver://serverName:portNumber;property=value |
| PostgreSQL | `org.postgresql.Driver` | jdbc:postgresql://hostname:port/databaseName |

#### Executing SQL

Once we have the `Connection` object, we can write our SQL and execute it:

```
Statement stmt = conn.createStatement();
String sql = "SELECT * FROM employees";
ResultSet rs = stmt.executeQuery(sql);
```

Alternatively, a `PreparedStatement` can be used. This interface gives us the flexibility of specifying parameters with the `?` symbol. It also protects against [SQL injection](https://en.wikipedia.org/wiki/SQL_injection) when user input is used by pre-compiling the SQL statement.

```
PreparedStatement ps = conn.prepareStatement(sql);
String sql = "SELECT * FROM employees WHERE age > ? AND location = ?";
ps.setInt(1, 40);
ps.setString(2, "New York");
ResultSet rs = ps.executeQuery();
```

The `Statement` and `PreparedStatement` also have additional methods for sending SQL, including:

- `.execute()` - for any kind of SQL statement, returns a `boolean`.
- `.executeUpdate()` - for DML statements, returns an `int` which is the number of rows affected.

#### Retrieving Results

Results from an SQL query are returned as a `ResultSet`, which can be iterated over to extract the data:

```
List<Employee> empList = new ArrayList<>();
while (rs.next()) {
  int id = rs.getInt("id");
  String name = rs.getString("first_name");
  empList.add(new Employee(id, name));
}
```

Further details about each of the steps for using JDBC are given in other lessons.

**Real World Application**

(Source: [https://www.oracle.com/java/technologies/industry-support.html](https://www.oracle.com/java/technologies/industry-support.html))

The following companies have endorsed the JDBC TM database access API and have built or are building JDBC-based products:

- Agave Software Design
- Asgard Software
- Atinav, Inc.
- BEA
- Borland
- Caribou Lake Software
- Daffodil Software
- DataMirror
- Dharma Systems Inc.
- Empress Software Inc.
- Esker Software
- Fujitsu Siemens Computers
- Gupta Technologies
- Hewlett-Packard
- Hit Software
- Hummingbird
- IBM's Database 2 (DB2)
- IBM's Informix Software Inc.
- IDS Software
- i-net software
- InterSystems Corporation
- iWay Software
- JNetDirect
- Minisoft
- MySQL
- NEON Systems
- Novell
- OpenLink Software
- Oracle Corporation
- Pervasive Software
- POET Software
- PostgreSQL
- Progress Software
- Quest Software
- RogueWave Software Inc.
- SAS Institute Inc.
- Siemens AG
- Sun Software
- Sunopsis S.A.
- Sybase Inc.
- Symantec
- Thunderstone
- Thought Inc.
- Trifox, Inc.
- Yard Software GmbH

**Implementation**

Java applications that need to communicate with the database must be programmed using the JDBC API. A JDBC Driver that supports a data source, such as Oracle or SQL Server, must be added to a Java application for JDBC support. This JDBC driver intelligently communicates with the respective data source. Below is an example of a small application that uses JDBC.

#### Creating a Simple JDBC Application

First, we'll add a Database Driver. We can search Maven Central ([https://central.sonatype.com/](https://central.sonatype.com/)) for "mysql" to find drivers. We'll add the below dependency to our Maven project's `pom.xml` file:

```
<dependency>
    <groupId>mysql</groupId>
    <artifactId>mysql-connector-java</artifactId>
    <version>8.0.33</version>
</dependency>
```

Now we can communicate with a MySQL database. Let's create a class that connects to and uses a database. The database is named `example` and contains a table named `example_table` that has an `id` column of type `INTEGER` and a `value` column of type `VARCHAR`. Please note that this example database is local and not available online.

Below is the class that uses the database:

```
import java.sql.*;
  
public class JDBCDemo {
    
    public static void main(String args[]) throws SQLException {

      // Database URL + credentials
        String url = "jdbc:mysql://localhost:3306/example";
        String username = "root";
        String password = "pass";

        // Obtain a connection using credentials
        Connection con = DriverManager.getConnection(
                url, username, password);

        // Create a Statement object
        Statement st = con.createStatement();

        // Execute the query using the Statement object
        String query = "INSERT INTO example_table VALUES (1, 'hello world')";
        int rowsUpdated = st.executeUpdate(query);
        
        System.out.println(rowsUpdated); // 1

        // Closing the connection
        con.close();
    }
} // class
```

The above example demonstrates the basic steps to access a database using JDBC. Note that you must import the `java.sql` package to provide basic SQL functionality and use the classes and interfaces of the package.

**Summary**

- JDBC stands for Java Database Connectivity. It is a relatively low-level API used to write Java code that interacts with relational databases via SQL.
- To interact with a database, we need to do several things:
  - Obtain a JDBC driver.
  - Open a connection using:
    - Database URL.
    - Username.
    - Password.
  - Execute an SQL statement using either:
    - `Statement`.
    - `PreparedStatement`.
    - `CallableStatement`.
  - Retrieve the results of executing the statement.
  - Close the connection.

**Practice Questions**

**1. What does JDBC stand for?**

- Java Data Backup Class
- JavaScript Database Collaboration
- Java Database Connectivity
- Java Database Collections API
**2. Which of these is NOT a step for interacting with a database using JDBC?**

- Obtain a JDBC driver
- Open a database connection
- Sign up for an account with Oracle
- Execute a SQL statement
**3. Which of these is NOT required for opening a database connection?**

- Database URL
- Programmer's static IP address
- Username
- Password

---

## JDBC Interfaces Classes

**Learning Objectives**

After completing this module, associates should be able to:

- Describe JDBC classes and interfaces

**Description**

The [JDBC classes and interfaces](https://docs.oracle.com/javase/8/docs/api/index.html?java/sql/package-summary.html) are located in the `java.sql` and `javax.sql` packages. There are several key classes and interfaces commonly encountered when writing JDBC code. In this topic, we'll go over each of them.

- `DriverManager` class - Used to load JDBC drivers and establish connections to a database.
  - Has the `getConnection(String url, String user, String password)` method - Attempts to establish a connection to the given database URL.
  - Documentation: [https://docs.oracle.com/javase/8/docs/api/java/sql/DriverManager.html](https://docs.oracle.com/javase/8/docs/api/java/sql/DriverManager.html)
- `DataSource` interface - For retrieving connections, an alternative to `DriverManager`.
  - Implementing classes are provided by the vendors, not by JDBC.
  - Documentation: [https://docs.oracle.com/javase/8/docs/api/javax/sql/DataSource.html?is-external=true](https://docs.oracle.com/javase/8/docs/api/javax/sql/DataSource.html?is-external=true)
- `Connection` interface - Represents a physical connection with a database.
  - Can be used to create statements with the following methods:
    - `createStatement()`: Creates a Statement object.
    - `prepareStatement(String sql)`: Creates a PreparedStatement object.
    - `prepareCall(String sql)`: Creates a CallableStatement object.
  - Can be used to manage database transactions with the following methods:
    - `setAutoCommit(boolean autoCommit)`: Sets this connection's auto-commit mode to the given state.
    - `rollback(Savepoint savepoint)`: Undoes all changes made in the current transaction and releases any database locks currently held by this Connection object.
    - `commit()`: Makes all changes made since the previous commit/rollback permanent and releases any database locks currently held by this Connection object.
    - `setSavepoint(String name)`: Creates a savepoint with the given name in the current transaction and returns the new Savepoint object that represents it.
  - Needs to be closed after use:
    - Has the `close()` method: Releases this Connection object's database and JDBC resources immediately instead of waiting for them to be automatically released.
    - Has the `isClosed()` method: Retrieves whether this Connection object has been closed.
  - Documentation: [https://docs.oracle.com/javase/8/docs/api/java/sql/Connection.html](https://docs.oracle.com/javase/8/docs/api/java/sql/Connection.html)
- `SQLException` class - A general exception thrown when something goes wrong while accessing the database.
- `Statement` interface - Used for executing static SQL statements.
  - Defines a constant, `RETURN_GENERATED_KEYS`, to indicate that generated PKs should be made available for retrieval.
  - Has the `execute(String sql, int autoGeneratedKeys)` method: Executes the given SQL statement, which may return multiple results. The second parameter is optional and can use `RETURN_GENERATED_KEYS` as a value.
  - Has the `executeQuery(String sql)` method: Executes the given SQL statement, returning a single ResultSet object.
  - Has the `executeUpdate(String sql)` method: Executes the given SQL statement, which may be an INSERT, UPDATE, or DELETE statement or an SQL statement that returns nothing, such as an SQL DDL statement. If DML is executed, the number of rows affected will be returned.
  - Documentation: [https://docs.oracle.com/javase/8/docs/api/java/sql/Statement.html](https://docs.oracle.com/javase/8/docs/api/java/sql/Statement.html)
- `PreparedStatement` interface - Represents pre-compiled SQL statements and extends the `Statement` interface.
  - Documentation: [https://docs.oracle.com/javase/8/docs/api/java/sql/PreparedStatement.html](https://docs.oracle.com/javase/8/docs/api/java/sql/PreparedStatement.html)
- `CallableStatement` interface - Used to execute stored procedures and extends the `PreparedStatement` interface.
  - Has methods that interact with stored procedures, such as getting and setting parameter values.
  - Documentation: [https://docs.oracle.com/javase/8/docs/api/java/sql/CallableStatement.html](https://docs.oracle.com/javase/8/docs/api/java/sql/CallableStatement.html)
- `ResultSet` interface - Represents data returned from the database.
  - Has the `next()` method: Moves the cursor forward one row from its current position.
  - Includes getter methods for retrieving values from the ResultSet object's rows.
  - Documentation: [https://docs.oracle.com/javase/8/docs/api/java/sql/ResultSet.html](https://docs.oracle.com/javase/8/docs/api/java/sql/ResultSet.html)

**Real World Application**

It's important to understand the JDBC (Java Database Connectivity) API's classes and interfaces for several reasons:

- **Database Operations**: JDBC classes and interfaces enable developers to perform a wide range of database operations, including querying, inserting, updating, and deleting data. By understanding these classes and interfaces, developers can write Java code to interact with databases efficiently and effectively.
- **Transaction Management**: JDBC supports transaction management, allowing developers to group multiple database operations into atomic units of work. Understanding JDBC's transaction-related classes and interfaces enables developers to implement transactional behavior in their applications, ensuring data integrity and consistency.
- **Error Handling**: JDBC provides mechanisms for handling database errors and exceptions gracefully. By understanding JDBC's exception handling classes and interfaces, developers can write robust error-handling code to deal with database-related issues effectively, improving application reliability and stability.
- **Integration with Frameworks**: Many Java frameworks and libraries rely on JDBC for database access. Understanding JDBC's classes and interfaces is essential for integrating Java applications with these frameworks and leveraging their database-related functionalities effectively.
- **Security Considerations**: JDBC applications may be vulnerable to security threats such as SQL injection attacks. Understanding JDBC's classes and interfaces helps developers implement secure coding practices to mitigate these risks, such as using parameterized queries and input validation.

Overall, knowledge of JDBC's classes and interfaces is essential for Java developers who work with databases, as it forms the foundation for building robust, scalable, and secure database-driven applications.

**Implementation**

This example demonstrates the use of the JDBC API and its classes and interfaces to successfully interface with a database.

#### Context

Let's say that we have a database with the following `Notes` table already persisted:

| id | content | priority |
| --- | --- | --- |
| 1 | take out trash | high |
| 2 | tues appt with dentist @10am | medium |
| 3 | remember to clean out the fridge | low |
| 4 | call Sammy | low |

In our application, we have a `Note` Java class:

```
public class Note {

  // fields
  private long id;
  private String content;
  private String priority;

  // ... constructors, getters, and setters omitted
}
```

#### Processing SQL Statements with JDBC Classes and Interfaces

In general, to process any SQL statement with JDBC, you follow these steps:

- Establish a connection.
- Create a statement.
- Execute the query.
- Process the ResultSet object.
- Close the connection.

With our database and `Note` class set up, let's write a class that defines some database operations where we follow these steps:

```
import java.sql.*;

public class App {
    // database URL + credentials
    String url = "jdbc:mysql://localhost:3306/example";
    String username = "root";
    String password = "pass";

    public Note addNote(String content, String priority) {

        // step 1 & 5: open connection to db and close when done
        try (Connection connection = DriverManager.getConnection(url, username, password)) {
            // step 2: create your statement
            PreparedStatement ps = connection.prepareStatement("INSERT INTO notes(content, priority) VALUES (?, ?)",
                    Statement.RETURN_GENERATED_KEYS);

            // assign any parameters their values
            ps.setString(1, content);
            ps.setString(2, priority);

            // step 3: execute statement
            ps.executeUpdate();

            ResultSet rs = ps.getGeneratedKeys();

            // step 4: process results:
            // while there is another record in the ResultSet to process...
            while (rs.next()) {
                // ... get the value of the first column in that ResultSet row...
                long resultId = rs.getLong(1);

                // ... and return a Note with the generated id in its state, as well as the
                // other values
                return new Note(resultId, content, priority);
            }
        } catch (SQLException e) {
            e.printStackTrace();
        }

        return null;
    }

    // read
    public Note getNoteById(long id) {

        // step 1 & 5: open connection to db and close when done
        try (Connection connection = DriverManager.getConnection(url, username, password)) {
            // step 2: create your statement
            PreparedStatement ps = connection.prepareStatement("SELECT * FROM notes WHERE id = ?");

            // assign any parameters their values
            ps.setLong(1, id);

            // step 3: execute statement
            ResultSet rs = ps.executeQuery();

            // step 4: process results:
            // while there is another record in the ResultSet to process...
            while (rs.next()) {
                // ... get the values from the respective columns ...
                long resultId = rs.getLong("id");
String content = rs.getString("content");
String priority = rs.getString("priority");

// ... and return a Note with those values as its state
return new Note(resultId, content, priority);
}
} catch (SQLException ex) {
    ex.printStackTrace();
}

// return null if unsuccessful
return null;

}

### Establishing Connections

First, establish a connection with the data source you want to use. We used the statement `Connection connection = DriverManager.getConnection(url, username, password)` to establish a connection using the variables `url`, `username`, and `password` that we defined at the beginning of the class.

### Creating Statements

A Statement is an interface that represents a SQL statement. You execute Statement objects, which generate ResultSet objects that represent a table of data returned by a database query. You need a Connection object to create a Statement object.

Our example created PreparedStatements with the following code:
```java
ResultSet rs = stmt.executeQuery(query);
```

and

```
PreparedStatement ps = connection.prepareStatement("SELECT * FROM notes WHERE id = ?");
```

#### Executing Queries

To execute a query, call an execute method from the Statement interface.

Our example executed statements with the following code:

```
ps.executeUpdate();
```

and

```
ResultSet rs = ps.executeQuery();
```

#### Processing ResultSet Objects

You access the data in a ResultSet object through a cursor. Note that this cursor is not a database cursor; it is a pointer that points to one row of data in the ResultSet object. Initially, the cursor is positioned before the first row. You call various methods defined in the ResultSet object to move the cursor.

In our example, we used the following code to process a ResultSet:

```
// while there is another record in the ResultSet to process...
while (rs.next()) {
    // ... get the values from the respective columns ...
    long resultId = rs.getLong("id");
    String content = rs.getString("content");
    String priority = rs.getString("priority");

    // ... and return a Note with those values as its state
    return new Note(resultId, content, priority);
}
```

#### Closing Connections

When you are finished using a Connection, Statement, or ResultSet object, call its close method to immediately release the resources it is using.

Alternatively, use a try-with-resources statement to automatically close Connection, Statement, and ResultSet objects, regardless of whether an SQLException has been thrown. The JDBC throws an SQLException when it encounters an error during an interaction with a data source. A try-with-resources statement consists of a try statement and one or more declared resources. Our example closes a connection using the following code:

```
// step 1 & 5: open connection to db and close when done
try (Connection connection = DriverManager.getConnection(url, username, password)) {
    // steps 2-4 omitted...
} catch (SQLException ex) {
    ex.printStackTrace();
}
```

**Summary**

The JDBC classes and interfaces are located in the `java.sql` and `javax.sql` packages. There are several key classes and interfaces that are commonly encountered when writing JDBC code:

- `DriverManager` class - used to make a connection with a database driver
- `DataSource` interface - for retrieving connections, an alternative to `DriverManager`
- `Connection` interface - represents a physical connection with a database
- `SQLException` class - a general exception thrown when something goes wrong while accessing the database
- `Statement` interface - used for executing static SQL statements
- `PreparedStatement` interface - represents pre-compiled SQL statements
- `CallableStatement` interface - used to execute stored procedures
- `ResultSet` interface - represents data returned from the database

**Practice Questions**

**1. Which of these is used for executing static SQL statements?**

- `Statement` interface
- `PreparedStatement` interface
- `CallableStatement` interface
- `ResultSet` interface
**2. Which of these is used for pre-compiled SQL statements?**

- `Statement` interface
- `PreparedStatement`
- `CallableStatement` interface
- `ResultSet` interface
**3. Which of these is used to execute stored procedures?**

- `Statement` interface
- `PreparedStatement` interface
- `CallableStatement` interface
- `ResultSet` interface
**4. Which of these represents data returned from the database?**

- `Statement` interface
- `PreparedStatement` interface
- `CallableStatement` interface
- `ResultSet` interface

---

## Result Set

**Learning Objectives**

After completing this module, you should be able to:

- Describe the ResultSet Interface and its purpose.
- Generate a ResultSet from the execution of a Statement or PreparedStatement.

**Description**

In the JDBC (Java Database Connectivity) library, a ResultSet represents the result of executing a query against a database. It provides methods to navigate and access the data returned by the query. ResultSet objects are generated from Statement objects after the execution of an associated SQL query. Simple Statements, PreparedStatements, and CallableStatements can all produce ResultSets.

A ResultSet contains a cursor that can move forward and backward through the result set data, allowing access to individual rows and their column values. With a ResultSet, you can retrieve data from SELECT queries, view and manipulate the current row, and retrieve metadata about the result set, such as column names and types. ResultSet provides a powerful and flexible way to handle query results in Java applications.

When a ResultSet is first obtained from a query, the cursor is set just before the first row of data. Calling the method `next()` is necessary initially to obtain the first row of data. The `next()` method returns a boolean value of true when there is data to return from the ResultSet and false when the end of the data has been reached. The default ResultSet type may only be traversed in one direction, meaning that once you have advanced the cursor using `next()`, you are unable to go back to a previous record.

**Real World Application**

ResultSet is commonly used in Java applications that interact with databases for a wide range of real-world scenarios, including:

1. **Data Retrieval**

- ResultSet is used to fetch and process data retrieved from SELECT queries. It allows developers to extract the result set row by row and access individual column values.

1. **Report Generation**

- When generating reports or exporting data from a database, ResultSet provides a convenient way to iterate over the query results and extract the necessary information for the report.

1. **Data Analysis**

- ResultSet can be utilized for performing data analysis and statistical calculations on query results. It enables developers to aggregate, summarize, or perform calculations on the returned data.

1. **Data Validation**

- ResultSet can be used to validate data against specific conditions or business rules. It allows developers to traverse the result set and apply custom validation logic.

**Implementation**

The following code snippet showcases a simple Employee class that is used when retrieving data from our database. This Employee model class uses a similar structure and naming conventions to our employees table in the database.

```
// Class used to represent data from our database
class Employee {
  private int empId;
  private String empName;
  private String empTitle;

  public Employee(int empId, String empName, String empTitle) {
    this.empId = empId;
    this.empName = empName;
    this.empTitle = empTitle;
  }
  // getters & setters below...
}
```

In this example, you can see that our Data Access Object (DAO) class, EmployeeDAO, creates a connection to the database and executes queries. In each method, a ResultSet object is returned from the execution of the query on the database, and we in turn populate one or more Employee object(s), as appropriate.

The method `next()` is used to advance the ResultSet cursor and obtain data from the ResultSet. Since this method returns a boolean, it can be used with an if-statement to check if a unique record was found, or it can be used with a while loop to iterate through all records contained in the ResultSet if we expect multiple records.

```
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.Statement;
import java.sql.SQLException;

import java.util.ArrayList;
import java.util.List;

class EmployeeDAO {
  // Credentials for the database. Typically, these would be kept in a separate 
  // class, a config file, or as environment variables.
  String db_url = "replace_with_valid_database_url";
  String db_user = "replace_with_valid_database_username";
  String db_pass = "replace_with_valid_database_password";

  public Employee selectEmployeeByName(String name) {
    // We use prepared statements here to prevent SQL Injection.
    PreparedStatement ps = null;

    // 'emp' represents the data to return from this method.
    Employee emp = null;

    // Our query to execute on the database.
    String query = "SELECT * FROM employees WHERE empName=?";
  
    try {
      // Get a connection to the database, represented by a Connection object.
      Connection conn = DriverManager.getConnection(db_url, db_user, db_pass);

      // The prepareStatement method on Connection objects returns a PreparedStatement.
      ps = conn.prepareStatement(query);

      // Set the placeholder (?) for our query.
      ps.setString(1, name);

      // A ResultSet object with data from the query is returned from executeQuery.
      ResultSet rs = ps.executeQuery();

      // Use the 'next()' method of ResultSet to check if there is data and
      // advance the cursor to that row if available.
      if (rs.next()) {

        // Create an Employee populated with data from the ResultSet.
        // We use the column names here, but we could also use the column index.
        emp = new Employee (
          rs.getInt("empId"),
          rs.getString("empName"),
          rs.getString("empTitle")
        );
      }
    } catch (SQLException e) {
      e.printStackTrace();
    }

    // Returns the data from the database. If no record existed, this will 
    // return null.
    return emp;
  }

  public List<Employee> selectAllEmployees() {
    // Here we use a Simple Statement since there are no parameters for the query.
    Statement st = null;
    ResultSet rs = null;

    // This method returns a collection (List) of Employee objects.
    ArrayList<Employee> eList = new ArrayList<Employee>();
    String query = "SELECT * FROM employees";
  
    try {
      // Get a connection to the database, represented by a Connection object.
      Connection conn = DriverManager.getConnection(db_url, db_user, db_pass);
      st = conn.createStatement();

      // The executeQuery method for Statement takes a String argument for the query.
      // This method returns a single ResultSet object.
      rs = st.executeQuery(query);
   
      // We use a while loop since we expect multiple records to be returned.
      while (rs.next()) {
        eList.add(
          // Here we use each column's index, but we could use the column name.
          // Notice that the column indexing starts at 1 for the ResultSet data.
          new Employee (
            rs.getInt(1),
            rs.getString(2),
            rs.getString(3)
          )
        );
      }
    } catch (SQLException e) {
      e.printStackTrace();
    }
    return eList;
  }

// Other code below...
}
```

**Summary**

- ResultSet is a powerful class that is used to represent data retrieved from JDBC queries on a database.
- ResultSet contains a cursor that allows for navigation and manipulation of data in the ResultSet.
- ResultSet objects are created by executing a query using a Statement, PreparedStatement, or CallableStatement object.

**Practice Questions**

**1. A ResultSet acts as a cursor and, by default, it can move forward through the result set to allow access to individual rows and their column values. True or False?**

- True
- False

---

## Setting Up The Utility Class

**Learning Objectives**

After completing this module, you should be able to:

- Implement the Utility Class to provide our Connection for JDBC API interaction with our database.
- Understand the importance of a Utility Class in providing Connections to our applications.

**Description**

Within our Java Application, we can leverage a Utility Class to handle the distribution of `connectionFactory` objects to other classes that require connections and requests to our database.

- This allows for ease of use when establishing the connection to the database by providing sensitive authorization credentials within a `db.properties` file that can be accessed by this Utility Class.
- This produces a single instance of the Utility Class.

**Real World Application**

Having a connection Utility Class in a Java application offers several benefits:

- **Centralized Configuration**: A connection Utility Class allows you to centralize database connection configuration, such as JDBC URL, username, and password. This makes it easier to manage and update database connection settings without modifying multiple parts of the application.
- **Abstraction of Connection Logic**: The Utility Class abstracts away the details of creating and managing database connections, providing a simple and consistent interface for obtaining connections. This abstraction shields the rest of the application from the complexities of JDBC connection management.
- **Facilitation of Testing**: Having a connection Utility Class makes it easier to write unit tests for database-related code. You can mock the connection Utility Class in unit tests to simulate database interactions, enabling isolated testing of other application components.
- **Security**: A connection Utility Class can help enhance security by encapsulating sensitive information, such as database credentials, and restricting access to them. This reduces the risk of exposing sensitive information in the application codebase.

Overall, a connection Utility Class provides a convenient and reliable way to manage database connections in Java applications, promoting centralized configuration, abstracting connection logic, and improving security.

**Implementation**

- First, we must establish a `db.properties` file inside our `src/main/resources` directory with the following information. This is important to include in your `.gitignore`, as we want to obfuscate this sensitive information. `url=jdbc:postgresql://localhost:5432/postgres
username=postgresql
password=password
`
- Next, we will create our Utility Class `ConnectionFactory` in the `util` package. **Pay close attention to the comments outlining what each block of code is handling for us inside this class.** `package com.revature.example.util;

import java.io.FileReader;
import java.io.IOException;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.util.Properties;

public class ConnectionFactory {

    /**
     * There are two class variables included within our ConnectionFactory 
     * Utility Class. First is the single connectionFactory object itself.
     * This will be passed along to any layer that will make requests to 
     * the database. Second is the props object of the Properties Class that
     * will allow us to access our db.properties to obtain our 
     * sensitive information.
     */
    private static final ConnectionFactory connectionFactory = new ConnectionFactory(); 
    private Properties props = new Properties();

    /**
     * We include a private constructor here to ensure that there are 
     * no other possibilities to create another instance of our 
     * ConnectionFactory object. Along with this, during the construction
     * of our connectionFactory object, we make sure we can load in 
     * our db.properties file, handling any potential exceptions thrown.
     */
    private ConnectionFactory(){ 
        try {
            props.load(new FileReader("src/main/resources/db.properties"));
        } catch (IOException e) {
            e.printStackTrace();
        }
    }

    /**
     * Next, we must also include a static method to obtain the single
     * instance of our connectionFactory, allowing this to be accessible
     * within other classes. This way we can provide the connectionFactory
     * which can subsequently invoke the getConnection() method when we
     * need to make requests to our database.
     */
    public static ConnectionFactory getConnectionFactory() {
        return connectionFactory;
    }

    /**
     * This method provides the ability for classes to utilize the
     * getConnection() method from our Utility Class and establish a
     * connection with our database that can be used to execute SQL 
     * statements through the Statement or PreparedStatement interfaces.
     * This will also check for any SQLException in case the information
     * provided in the db.properties is incorrect.
     */
    public Connection getConnection(){
        try {
            return DriverManager.getConnection(
                props.getProperty("url"),    
                props.getProperty("username"), 
                props.getProperty("password")
            );
        } catch (SQLException e) {
            e.printStackTrace();
            return null;
        }
    }
}
`

**Summary**

The `ConnectionFactory` Utility Class handles the distribution of `connectionFactory` objects to other classes that require connections and requests to our database.

- This allows for ease of use when establishing the connection to the database by providing sensitive authorization credentials within a `db.properties` file that can be accessed by this Utility Class.
- This produces a single instance of the Utility Class.

**Practice Questions**

**1. Why do we use a db.properties file with our ConnectionFactory?**

- The db.properties obfuscates the sensitive information for connecting to the database
- The db.properties points to the URL for our specific database
- All of the above
- None of the above

---

## Data Access Object (dao)

**Learning Objectives**

After completing this module, you should be able to:

- Explain what a Data Access Object handles for us.
- Understand the role of abstraction in this design pattern.

**Description**

Data Access Objects (DAOs) are a design pattern commonly used in Java applications for managing the interaction between the application logic and the data persistence layer. DAOs provide an abstraction layer that separates the business logic from the underlying data access mechanisms, such as databases or APIs.

- Allows data access mechanisms to change independently of the code that uses the information.
- Can provide access to a particular resource without coupling to the business logic.
- The interface allows for no direct relation to the data resource access mechanism.
- This is a form of abstraction from OOP to hide the implementation details of our DAO class.
- Follows a clean and standardized interface performing CRUD operations.

**Real World Application**

DAOs are widely used in various types of Java applications, including:

1. Enterprise Applications

- DAOs are commonly used in large-scale enterprise applications where data access needs to be managed across multiple modules and components. They provide a centralized and consistent approach to accessing and manipulating data.

1. Web Applications

- DAOs are essential for web applications that interact with databases. They help abstract the database operations, provide a layer of security, and ensure data integrity.

**Implementation**

There are two primary steps to applying the DAO design pattern to an application:

1. Create a DAO interface with the desired CRUD operation methods.
2. Create subclasses to implement the interface.

#### DAO Interface:

- This defines the contract or API for accessing and manipulating the data. It specifies the methods for CRUD operations and any additional operations specific to the data entity.

The DAO design pattern creates a basic interface to allow for modularity, for instance, providing different implementations based on SQL syntax.

```

public interface MemberDao{
    // Insert statement to add a new record
    public Member createMember(Member newMember);

    // Select query for all records
    public List<Member> findAllMembers();

    // Select query for a specific record
    public Member findMemberByEmail(String email);

    // Update statement for a specific record
    public boolean updateMember(Member updatedMember);

    // Delete statement for a specific record
    public boolean deleteMemberByEmail(String email);

}

```

#### DAO Implementation:

- The DAO implementation class provides the actual implementation of the methods defined in the DAO interface. It interacts with the underlying data storage mechanism, such as a database, to perform the necessary operations. Note that this implementation uses the "Setting Up the Utility Class" topic's `ConnectionFactory` class.

```

public class MemberDaoImpl implements MemberDao {
    @Override
    public Member createMember(Member newMember) {

        // Here, we use a try-with-resources statement, which will close the connection automatically.
        // This is useful if we want to create new connections each time we query the database. Another strategy
        // would be to create a static connection that is not closed.
        try (Connection conn = ConnectionFactory.getConnectionFactory().getConnection()){
            // Here, we prepare an SQL query to be executed on the database.
            String sql = "INSERT INTO members (email, password, full_name, experience_months, registration_date) VALUES (?,?,?,?,?)"; 

            // The prepareStatement method will allow for setting the values in the placeholders (‘?’) in the query string.
            PreparedStatement ps = conn.prepareStatement(sql);

            // Here, we set the values of the placeholders (’?’).
            // The first argument is the index of the placeholder, starting at 1, the second argument is the value.
            // Although this example sets the values in order, 1 - 5, we can set them in any order.
            ps.setString(1, newMember.getEmail());
            ps.setString(2, newMember.getPassword());
            ps.setString(3, newMember.getFullName());
            ps.setInt(4, newMember.getExperienceMonths());
            ps.setDate(5, newMember.getRegistrationDate());

            // The executeUpdate method runs the query on the database and returns an int equal to the number of records affected.
            int checkInsert = ps.executeUpdate(); 

            // Here, we check if the record was inserted or not. If the value is 0, the record was not inserted.
            if(checkInsert == 0){
                // This ‘ResourcePersistanceException’ communicates to the rest of our code that the insertion was not successful.
                throw new ResourcePersistanceException("Member was not entered into the database.");
            }

            // If the insertion is successful, we will return a representation of the object inserted.
            return newMember;

        } catch (SQLException e) {
            e.printStackTrace();
        }

        // Return null if something went wrong.
        return null;
    }

    @Override
    public List<Member> findAllMembers() {
        try (Connection conn = ConnectionFactory.getConnectionFactory().getConnection()){
            // This method will return a collection of objects from the database.
            List<Member> members = new LinkedList<>();

            // The query to execute on the database.
            String sql = "SELECT * FROM members"; 

            // Here, we use a simple statement instead of a prepared statement. 
            // We have no fear of SQL injection in this case since the query does not take any input from the user.
            Statement s = conn.createStatement(); 

            // The executeQuery statement will return a ResultSet with data from the database.
            ResultSet rs = s.executeQuery(sql);

            // The next() method will return true while data still exists in the ResultSet.
            while(rs.next()){ 
                // For each record in the result set, we will create a Member object and add it to a list which we will return.
                Member member = new Member();
                // We are using the setter methods on the ‘Member’ object to set values to instance fields.
                // Using the ResultSet we can get the value of each column. Note that the column index can be used as well.
                member.setEmail(rs.getString("email"));
                member.setFullName(rs.getString("full_name"));
                member.setExperienceMonths(rs.getInt("experience_months"));
                member.setRegistrationDate(rs.getDate("registration_date"));
                member.setPassword(rs.getString("password"));

                // Add the newly created member to the list.
                members.add(member);
            }

            // After populating the list, return the retrieved data.
            return members;

        } catch (SQLException e) {
            e.printStackTrace();
        }

        // Return null if no records are found, or if something went wrong.
        return null;
    }

    @Override
    public Member findMemberByEmail(String email) {
        try(Connection conn = ConnectionFactory.getConnectionFactory().getConnection()){
            String sql = "SELECT * FROM members WHERE email = ?";

            PreparedStatement ps = conn.prepareStatement(sql);

            ps.setString(1, email);

            ResultSet rs = ps.executeQuery();

            // If the next() method returns false when called, no record was located, so we throw an exception.
            if(!rs.next()){
                throw new InvalidUserInputException("Entered information is incorrect for login; please try again.");
            }

            // Create object to return.
            Member member = new Member();

            // Here, we use the column index instead of the column name. This indexing starts at 1 instead of 0.
            member.setEmail(rs.getString(1)); // Column 1 is email.
            member.setPassword(rs.getString(2)); // Column 2 is password.
            member.setFullName(rs.getString(3)); // Column 3 is full_name.
            member.setExperienceMonths(rs.getInt(4)); // Column 4 is experience_months.
            member.setRegistrationDate(rs.getDate(5)); // Column 5 is registration_date.

            // Return populated object from database.
            return member;

        } catch (SQLException e){
            e.printStackTrace();
        }

        // Return null if no record is found.
        return null;
    }

    @Override

    public boolean updateMember(Member updatedMember) {
        try (Connection conn = ConnectionFactory.getConnectionFactory().getConnection()){
            String sql = "UPDATE members SET password = ? , full_name = ? , experience_months = ? , registration_date = ? WHERE email = ?";
            PreparedStatement ps = conn.prepareStatement(sql);

            ps.setString(1, updatedMember.getPassword());
            ps.setString(2, updatedMember.getFullName());
            ps.setInt(3, updatedMember.getExperienceMonths());
            ps.setDate(4, updatedMember.getRegistrationDate());

            // Remember that we set the value of the placeholders for the PreparedStatement query.
            // Here, we are setting the email for the search condition ‘WHERE email = ?’.
            ps.setString(5, updatedMember.getEmail());

            int checkInsert = ps.executeUpdate(); 

            if(checkInsert == 0){
                throw new ResourcePersistanceException("Member was not entered into the database.");
            }

            // Instead of returning a representation for the object, we can return true or false to represent if the
```

update was successful or not
 return true;

```
    } catch (SQLException e) {  
        e.printStackTrace();  
        return false;  
    }  
}  

@Override  
public boolean deleteMemberById(String email) {  

    try (Connection conn = ConnectionFactory.getConnectionFactory().getConnection()){  
        String sql = "DELETE FROM members WHERE email = ?";  

        PreparedStatement ps = conn.prepareStatement(sql);  

        ps.setString(1, email);  

        int checkInsert = ps.executeUpdate();  

        if(checkInsert == 0){  
            throw new ResourcePersistenceException("Member was not entered into the database.");  
        }  

        // deletion was successful  
        return true;  

    } catch (SQLException e) {  
        e.printStackTrace();  
        // deletion was unsuccessful  
        return false;  
    }  
}  
```

}

**Summary**

Data Access Objects (DAOs) provide a standardized and abstracted way of accessing and manipulating data in Java applications. By separating the data access logic from the business logic, DAOs promote modularity, maintainability, and flexibility. They are commonly used in enterprise applications, web applications, and mobile applications to interact with various data storage systems. Implementing DAOs involves creating a DAO interface, its implementation class, an entity class, and configuring the data source.

**Practice Questions**

**1. What pillar of OOP is the DAO an example of?**

- Abstraction
- Encapsulation
- Polymorphism
- Inheritence

---

## Navigating Result Set Rows

**Learning Objectives**

After completing this module, you should be able to:

- Navigate the ResultSet
- Understand the different methods available for use and how they work
- Effectively retrieve and process the desired data from the query results.

**Description**

When working with JDBC (Java Database Connectivity) and retrieving data from a database using a ResultSet, it is essential to understand how to navigate through the rows of the result set. Navigating the result set rows allows you to access and process individual records returned by a SQL query.

The ResultSet provides methods to move the cursor within the result set, allowing traversal of rows in different directions. By understanding how to navigate the result set rows, you can effectively retrieve and process the desired data from the query results.

### Methods available on ResultSet to navigate

`next()`

- Moves the cursor to the next row in the result set and returns true if a valid row exists. This method is typically used in a loop to iterate through all rows.

`previous()`

- Moves the cursor to the previous row in the result set and returns true if a valid row exists.

`first()`

- Moves the cursor to the first row in the result set and returns true if a valid row exists.

`last()`

- Moves the cursor to the last row in the result set and returns true if a valid row exists.

`absolute(int row)`

- Moves the cursor to the specified row number, where the first row is 1. Returns true if the specified row is valid.

`relative(int rows)`

- Moves the cursor forward or backward by the specified number of rows. The argument can be positive or negative, indicating the direction and magnitude of movement.

`isFirst()`

- Returns true if the cursor is currently positioned at the first row in the result set.

`isLast()`

- Returns true if the cursor is currently positioned at the last row in the result set.

**Real World Application**

Navigating result set rows is a common requirement in various Java applications that interact with databases. Some real-world scenarios where navigating result set rows is applicable include:

1. Data Display

- Displaying data in a user interface or console application where each row represents a record from the query results.

1. Data Processing

- Performing calculations, transformations, or validations on individual rows of the result set.

1. Data Export

- Exporting query results to different file formats or external systems, where navigation is necessary to process each row and generate the desired output.

**Implementation**

### Examples of the syntax with comments on how each navigation method works for ResultSet

```
// Assuming a valid Connection object and SQL query execution

try (Connection connection = ConnectionFactory.getConnectionFactory().getConnection()){

    // Create a Statement or PreparedStatement
    Statement statement = connection.createStatement();

    // Execute the SQL query
    ResultSet resultSet = statement.executeQuery("SELECT * FROM members");

    // Move the cursor to the next row
    while (resultSet.next()) {
        // Retrieve column values from the current row
        int id = resultSet.getInt("id");
        String name = resultSet.getString("name");
        int age = resultSet.getInt("age");

        // Process or display the retrieved data
        Member member = new Member();
        member.setId(id);
        member.setName(name);
        member.setAge(age);

        System.out.println(member);
        // Move to the next row and repeat the loop
    }

    // Move the cursor to the previous row
    resultSet.afterLast(); // Move to the end of the result set
    while (resultSet.previous()) {
        // Retrieve column values from the current row
        // Process or display the retrieved data

        // Move to the previous row and repeat the loop
    }

    // Move the cursor to the first row
    resultSet.first();
    if (!resultSet.isBeforeFirst()) {
        // Retrieve column values from the first row
        // Process or display the retrieved data
    }

    // Move the cursor to the last row
    resultSet.last();
    if (!resultSet.isAfterLast()) {
        // Retrieve column values from the last row
        // Process or display the retrieved data
    }

    // Move the cursor to a specific row
    resultSet.absolute(5); // Move to the 5th row
    if (resultSet.isBeforeFirst() || resultSet.isAfterLast()) {
        // The specified row is invalid
    } else {
        // Retrieve column values from the specified row
        // Process or display the retrieved data
    }
}
```

**Summary**

Navigating result set rows is an essential aspect of working with JDBC and retrieving data from a database. By using methods like `next()`, `previous()`, `first()`, `last()`, `absolute()`, and `relative()` provided by the ResultSet interface, developers can traverse through the result set and process each row individually. This capability is valuable in various real-world applications, including data display, processing, and export. Understanding and implementing result set row navigation enables efficient and effective handling of query results in Java applications.

**Practice Questions**

**1. What does the `next()` method do on the ResultSet?**

- Returns a true value if the next row does exist.
- Moves the cursor to the next row.
- Moves the cursor to the next row in the result set and returns true if a valid row exists.
- None of the above.

---

