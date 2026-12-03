/*
   CI integrity checks. Run after scripts 01-12.
   Every check THROWs on failure, so sqlcmd -b returns a non-zero exit code.
   Write tests run inside transactions that are rolled back.
*/
USE BankCore;
SET NOCOUNT ON;
GO

DECLARE @n BIGINT;

SELECT @n = COUNT(*) FROM dbo.Transactions;
IF @n < 107500 THROW 50900, 'Expected at least 107,500 transactions (7,500 opening + 100,000 generated).', 1;
PRINT CONCAT('ok  transactions: ', @n);

SELECT @n = COUNT(*) FROM dbo.Accounts A LEFT JOIN dbo.Customers C ON A.CustomerID = C.CustomerID WHERE C.CustomerID IS NULL;
IF @n <> 0 THROW 50901, 'Orphan accounts found.', 1;
PRINT 'ok  no orphan accounts';

SELECT @n = COUNT(*) FROM dbo.TransactionEntries E LEFT JOIN dbo.Transactions T ON E.TransactionID = T.TransactionID WHERE T.TransactionID IS NULL;
IF @n <> 0 THROW 50902, 'Orphan ledger entries found.', 1;
PRINT 'ok  no orphan ledger entries';

SELECT @n = COUNT(*) FROM (
    SELECT T.TransactionID
    FROM dbo.Transactions T
    LEFT JOIN dbo.TransactionEntries E ON T.TransactionID = E.TransactionID
    WHERE T.TransactionStatus = 'SUCCESS'
    GROUP BY T.TransactionID
    HAVING COUNT(E.EntryID) <> 2
        OR SUM(CASE WHEN E.EntryType = 'DEBIT' THEN E.Amount ELSE -E.Amount END) <> 0
) X;
IF @n <> 0 THROW 50903, 'Successful transactions without exactly two balanced entries.', 1;
PRINT 'ok  every successful transaction has 1 debit + 1 credit that balance';

SELECT @n = COUNT(*) FROM dbo.Transactions T JOIN dbo.TransactionEntries E ON T.TransactionID = E.TransactionID
WHERE T.TransactionStatus IN ('FAILED', 'REVERSED');
IF @n <> 0 THROW 50904, 'Failed or reversed transactions have ledger entries.', 1;
PRINT 'ok  failed transactions have no ledger entries';

SELECT @n = COUNT(*) FROM dbo.Transactions WHERE Amount <= 0;
IF @n <> 0 THROW 50905, 'Non-positive transaction amounts found.', 1;
PRINT 'ok  all amounts positive';

SELECT @n = COUNT(*) FROM dbo.vw_AccountBalanceReconciliation WHERE Difference <> 0;
IF @n <> 0 THROW 50906, 'Balance snapshot does not match the ledger.', 1;
PRINT 'ok  balance snapshot matches the ledger';

SELECT @n = COUNT(*) FROM dbo.vw_AccountBalances WHERE AccountNumber <> '999999999999' AND CurrentBalance < 0;
IF @n <> 0 THROW 50907, 'Customer accounts with negative balances found.', 1;
PRINT 'ok  no negative customer balances';
GO

/* A valid transfer moves exactly the amount, once. */
DECLARE @t0 BIGINT = (SELECT COUNT(*) FROM dbo.Transactions);
DECLARE @a0 DECIMAL(18,2) = (SELECT CurrentBalance FROM dbo.vw_AccountBalances WHERE AccountID = 1);
DECLARE @b0 DECIMAL(18,2) = (SELECT CurrentBalance FROM dbo.vw_AccountBalances WHERE AccountID = 2);
BEGIN TRAN;
EXEC dbo.usp_TransferMoney @FromAccountID = 1, @ToAccountID = 2, @Amount = 100, @Description = 'CI transfer test';
DECLARE @t1 BIGINT = (SELECT COUNT(*) FROM dbo.Transactions);
DECLARE @a1 DECIMAL(18,2) = (SELECT CurrentBalance FROM dbo.vw_AccountBalances WHERE AccountID = 1);
DECLARE @b1 DECIMAL(18,2) = (SELECT CurrentBalance FROM dbo.vw_AccountBalances WHERE AccountID = 2);
ROLLBACK;
IF @t1 - @t0 <> 1 OR @a0 - @a1 <> 100 OR @b1 - @b0 <> 100
    THROW 50910, 'A valid transfer did not move exactly 100 from account 1 to account 2.', 1;
PRINT 'ok  valid transfer moves exactly the amount';
GO

/* An overdraft is refused and leaves no trace. */
DECLARE @t0 BIGINT = (SELECT COUNT(*) FROM dbo.Transactions), @err INT = 0;
BEGIN TRY
    EXEC dbo.usp_TransferMoney @FromAccountID = 1, @ToAccountID = 2, @Amount = 999999999999, @Description = 'CI overdraft test';
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();
    IF XACT_STATE() <> 0 ROLLBACK;
END CATCH;
IF @err <> 50005 THROW 50911, 'Overdraft was not refused with error 50005.', 1;
IF (SELECT COUNT(*) FROM dbo.Transactions) <> @t0 THROW 50912, 'A refused transfer left rows behind.', 1;
PRINT 'ok  overdraft refused, nothing written';
GO

/* The posting trigger rejects an unbalanced transaction. */
DECLARE @err INT = 0, @id BIGINT;
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO dbo.Transactions (ReferenceNumber, TransactionType, TransactionStatus, Amount, Description)
    VALUES ('CI-UNBALANCED', 'TRANSFER', 'PENDING', 100, 'CI trigger test');
    SET @id = SCOPE_IDENTITY();
    INSERT INTO dbo.TransactionEntries (TransactionID, AccountID, EntryType, Amount)
    VALUES (@id, 1, 'DEBIT', 100), (@id, 2, 'CREDIT', 60);
    UPDATE dbo.Transactions SET TransactionStatus = 'SUCCESS' WHERE TransactionID = @id;
    ROLLBACK;
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();
    IF XACT_STATE() <> 0 ROLLBACK;
END CATCH;
IF @err <> 50301 THROW 50913, 'Unbalanced posting was not rejected with error 50301.', 1;
PRINT 'ok  trigger rejects debit <> credit';
GO

/* The posting trigger rejects a transaction with one entry. */
DECLARE @err INT = 0, @id BIGINT;
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO dbo.Transactions (ReferenceNumber, TransactionType, TransactionStatus, Amount, Description)
    VALUES ('CI-ONE-ENTRY', 'TRANSFER', 'PENDING', 100, 'CI trigger test');
    SET @id = SCOPE_IDENTITY();
    INSERT INTO dbo.TransactionEntries (TransactionID, AccountID, EntryType, Amount) VALUES (@id, 1, 'DEBIT', 100);
    UPDATE dbo.Transactions SET TransactionStatus = 'SUCCESS' WHERE TransactionID = @id;
    ROLLBACK;
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();
    IF XACT_STATE() <> 0 ROLLBACK;
END CATCH;
IF @err <> 50300 THROW 50914, 'One-entry posting was not rejected with error 50300.', 1;
PRINT 'ok  trigger rejects a posting without exactly two entries';
GO

/* Ledger entries cannot be attached to a failed transaction. */
DECLARE @err INT = 0, @id BIGINT;
BEGIN TRY
    BEGIN TRAN;
    INSERT INTO dbo.Transactions (ReferenceNumber, TransactionType, TransactionStatus, Amount, Description)
    VALUES ('CI-FAILED', 'TRANSFER', 'FAILED', 100, 'CI trigger test');
    SET @id = SCOPE_IDENTITY();
    INSERT INTO dbo.TransactionEntries (TransactionID, AccountID, EntryType, Amount) VALUES (@id, 1, 'DEBIT', 100);
    ROLLBACK;
END TRY
BEGIN CATCH
    SET @err = ERROR_NUMBER();
    IF XACT_STATE() <> 0 ROLLBACK;
END CATCH;
IF @err <> 50302 THROW 50915, 'Entry on a FAILED transaction was not rejected with error 50302.', 1;
PRINT 'ok  failed transactions cannot get ledger entries';
GO

PRINT 'all integrity checks passed';
