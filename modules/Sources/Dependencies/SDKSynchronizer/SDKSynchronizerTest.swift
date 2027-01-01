//
//  SDKSynchronizerTest.swift
//  stealth
//
//  Test/preview stubs for SDKSynchronizerClient.
//

import Combine
import ComposableArchitecture
import Foundation
import Utils

extension SDKSynchronizerClient: TestDependencyKey {
    public static let previewValue: SDKSynchronizerClient = Self.mock()

    public static let testValue: SDKSynchronizerClient = Self(
        stateStream: unimplemented("\(Self.self).stateStream", placeholder: Empty().eraseToAnyPublisher()),
        latestState: unimplemented("\(Self.self).latestState", placeholder: .zero),
        prepareWith: unimplemented("\(Self.self).prepareWith"),
        start: unimplemented("\(Self.self).start"),
        stop: unimplemented("\(Self.self).stop"),
        isWalletPrepared: unimplemented("\(Self.self).isWalletPrepared", placeholder: false),
        refreshNow: unimplemented("\(Self.self).refreshNow"),
        getConfirmedBalance: unimplemented("\(Self.self).getConfirmedBalance", placeholder: DrkAmount(0)),
        getReceiveAddress: unimplemented("\(Self.self).getReceiveAddress"),
        getAddress: unimplemented("\(Self.self).getAddress"),
        generateNewAddress: unimplemented("\(Self.self).generateNewAddress"),
        listAddresses: unimplemented("\(Self.self).listAddresses", placeholder: []),
        pinReceiveAddress: unimplemented("\(Self.self).pinReceiveAddress"),
        getAllTransactions: unimplemented("\(Self.self).getAllTransactions"),
        proposeTransfer: unimplemented("\(Self.self).proposeTransfer"),
        estimateFee: unimplemented("\(Self.self).estimateFee", placeholder: DrkAmount(10_000)),
        sendTransaction: unimplemented("\(Self.self).sendTransaction"),
        setUnifomrV4Enabled: unimplemented("\(Self.self).setUnifomrV4Enabled"),
        shareClueKey: unimplemented("\(Self.self).shareClueKey", placeholder: false),
        sendPaymentNotice: unimplemented("\(Self.self).sendPaymentNotice"),
        paymentNotice: unimplemented("\(Self.self).paymentNotice"),
        getTransactionMemo: unimplemented("\(Self.self).getTransactionMemo"),
        getTransactionRecipient: unimplemented("\(Self.self).getTransactionRecipient"),
        listDaos: unimplemented("\(Self.self).listDaos"),
        listProposals: unimplemented("\(Self.self).listProposals"),
        getProposal: unimplemented("\(Self.self).getProposal"),
        daoProposeTransfer: unimplemented("\(Self.self).daoProposeTransfer"),
        daoVote: unimplemented("\(Self.self).daoVote"),
        daoExec: unimplemented("\(Self.self).daoExec"),
        daoTreasury: unimplemented("\(Self.self).daoTreasury"),
        daoCreate: unimplemented("\(Self.self).daoCreate"),
        daoImport: unimplemented("\(Self.self).daoImport"),
        daoFund: unimplemented("\(Self.self).daoFund"),
        daoExportRole: unimplemented("\(Self.self).daoExportRole"),
        tokenGenerate: unimplemented("\(Self.self).tokenGenerate"),
        tokenMint: unimplemented("\(Self.self).tokenMint"),
        tokenFreeze: unimplemented("\(Self.self).tokenFreeze"),
        listMintAuthorities: unimplemented("\(Self.self).listMintAuthorities"),
        wipe: unimplemented("\(Self.self).wipe"),
        nukeLocalDatabases: unimplemented("\(Self.self).nukeLocalDatabases"),
        rewind: unimplemented("\(Self.self).rewind", placeholder: Empty().eraseToAnyPublisher()),
        listTokenBalances: unimplemented("\(Self.self).listTokenBalances"),
        lightwalletChainTip: unimplemented("\(Self.self).lightwalletChainTip")
    )

    /// Test/preview client that does not emit synchronizer stream updates.
    public static let inert = SDKSynchronizerClient(
        stateStream: { Empty().eraseToAnyPublisher() },
        latestState: { .zero },
        prepareWith: { _, _, _ in },
        start: { _ in },
        stop: { },
        isWalletPrepared: { false },
        refreshNow: { },
        getConfirmedBalance: { DrkAmount(0) },
        getReceiveAddress: { _ in nil },
        getAddress: { nil },
        generateNewAddress: { "" },
        listAddresses: { [] },
        pinReceiveAddress: { _ in },
        getAllTransactions: { [] },
        proposeTransfer: { _, _, _, _, _ in Proposal(estimatedFee: 10_000) },
        estimateFee: { _, _, _ in 10_000 },
        sendTransaction: { _, _, _, _, _ in DarkfiTransactionOverview.mocks[0] },
        setUnifomrV4Enabled: { _ in },
        shareClueKey: { _, _ in false },
        sendPaymentNotice: { _, _ in },
        paymentNotice: { _ in throw DarkfiError(message: "Unavailable") },
        getTransactionMemo: { _ in nil },
        getTransactionRecipient: { _ in nil },
        listDaos: { [] },
        listProposals: { _ in [] },
        getProposal: { _ in nil },
        daoProposeTransfer: { _, _, _, _, _ in "stub_bulla" },
        daoVote: { _, _ in "stub_tx_hash" },
        daoExec: { _ in "stub_tx_hash" },
        daoTreasury: { _ in "Not scanned yet" },
        daoCreate: { _, _, _, _, _, _ in "stub_dao" },
        daoImport: { _, _ in "stub_dao" },
        daoFund: { _, _, _ in "stub_tx_hash" },
        daoExportRole: { _, _ in "stub_role" },
        tokenGenerate: { _ in "stub_token" },
        tokenMint: { _, _, _ in "stub_tx_hash" },
        tokenFreeze: { _ in "stub_tx_hash" },
        listMintAuthorities: { [] },
        wipe: { },
        nukeLocalDatabases: { },
        rewind: {
            Just(()).setFailureType(to: Error.self).eraseToAnyPublisher()
        },
        listTokenBalances: { [] },
        lightwalletChainTip: { 0 }
    )

    /// Preview/mock value with sample data
    public static func mock(
        balance: DrkAmount = 1_2345_0000, // 1.2345 DRK
        transactions: [DarkfiTransactionOverview] = DarkfiTransactionOverview.mocks
    ) -> SDKSynchronizerClient {
        Self(
            stateStream: {
                Just(SynchronizerState(
                    syncStatus: .synced,
                    confirmedBalance: balance,
                    latestBlockHeight: 100_000
                ))
                .eraseToAnyPublisher()
            },
            latestState: {
                SynchronizerState(
                    syncStatus: .synced,
                    confirmedBalance: balance,
                    latestBlockHeight: 100_000
                )
            },
            prepareWith: { _, _, _ in },
            start: { _ in },
            stop: { },
            isWalletPrepared: { true },
            refreshNow: { },
            getConfirmedBalance: { balance },
            getReceiveAddress: { _ in
                DarkfiAddress(stringEncoded: "darkfi1qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqxpreview")
            },
            getAddress: {
                DarkfiAddress(stringEncoded: "darkfi1qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqxpreview")
            },
            generateNewAddress: { "darkfi1new_preview_address" },
            listAddresses: {
                ["darkfi1qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqxpreview"]
            },
            pinReceiveAddress: { _ in },
            getAllTransactions: { transactions },
            proposeTransfer: { _, _, _, _, _ in
                Proposal(estimatedFee: 10_000)
            },
            estimateFee: { _, _, _ in 10_000 },
            sendTransaction: { _, amount, recipient, memo, _ in
                let recipientAddr: String? = {
                    if case let .address(addr) = recipient { return addr }
                    return nil
                }()
                return DarkfiTransactionOverview(
                    rawId: UUID().uuidString,
                    timestampEpochSeconds: Date().timeIntervalSince1970,
                    totalAtomicValue: amount,
                    fee: 10_000,
                    isSending: true,
                    status: "Broadcasted",
                    contractSummary: "Money::TransferV1",
                    recipientAddress: recipientAddr,
                    memo: memo?.text
                )
            },
            setUnifomrV4Enabled: { _ in },
            shareClueKey: { _, _ in true },
            sendPaymentNotice: { _, _ in },
            paymentNotice: { _ in throw DarkfiError(message: "Unavailable") },
            getTransactionMemo: { _ in nil },
            getTransactionRecipient: { _ in nil },
            listDaos: { [] },
            listProposals: { _ in [] },
            getProposal: { _ in nil },
            daoProposeTransfer: { _, _, _, _, _ in "mock_bulla" },
            daoVote: { _, _ in "mock_tx_hash" },
            daoExec: { _ in "mock_tx_hash" },
            daoTreasury: { _ in "Not scanned yet" },
            daoCreate: { _, _, _, _, _, _ in "mock_dao" },
            daoImport: { _, _ in "mock_dao" },
            daoFund: { _, _, _ in "mock_tx_hash" },
            daoExportRole: { _, _ in "mock_role" },
            tokenGenerate: { _ in "mock_token" },
            tokenMint: { _, _, _ in "mock_tx_hash" },
            tokenFreeze: { _ in "mock_tx_hash" },
            listMintAuthorities: { [] },
            wipe: { },
            nukeLocalDatabases: { },
            rewind: {
                Just(()).setFailureType(to: Error.self).eraseToAnyPublisher()
            },
            listTokenBalances: { [] },
            lightwalletChainTip: { 100_000 }
        )
    }
}

// MARK: - Mock data

extension DarkfiTransactionOverview {
    public static let mocks: [DarkfiTransactionOverview] = [
        DarkfiTransactionOverview(
            rawId: "tx_001",
            minedHeight: 99_990,
            timestampEpochSeconds: Date().addingTimeInterval(-3600).timeIntervalSince1970,
            totalAtomicValue: 5000_0000,
            fee: 10_000,
            isSending: false,
            status: "Confirmed",
            contractSummary: "Money::TransferV1",
            recipientAddress: "darkfi1...",
            memo: "Payment received"
        ),
        DarkfiTransactionOverview(
            rawId: "tx_002",
            minedHeight: 99_985,
            timestampEpochSeconds: Date().addingTimeInterval(-7200).timeIntervalSince1970,
            totalAtomicValue: 2500_0000,
            fee: 10_000,
            isSending: true,
            status: "Broadcasted",
            contractSummary: "DAO::ProposeV1",
            recipientAddress: nil,
            memo: nil
        ),
        DarkfiTransactionOverview(
            rawId: "tx_003",
            minedHeight: 99_950,
            timestampEpochSeconds: Date().addingTimeInterval(-86400).timeIntervalSince1970,
            totalAtomicValue: 10_0000_0000,
            fee: 10_000,
            isSending: false,
            status: "Reverted",
            contractSummary: "Money::TransferV1",
            recipientAddress: nil,
            memo: "Welcome to DarkFi"
        )
    ]
}
